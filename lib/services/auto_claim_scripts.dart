import 'dart:convert';
import '../models/game_models.dart';

/// Parsed per-tick result emitted by [AutoClaimScripts.evaluateClaimStepJs].
class AutoClaimStepResult {
  final String status; // working | claimed | already_owned | needs_login | needs_user | skipped
  final String step;
  final String storeDetected;
  final bool didAction;

  const AutoClaimStepResult({
    required this.status,
    required this.step,
    this.storeDetected = 'unknown',
    this.didAction = false,
  });

  bool get isTerminal =>
      status == 'claimed' || status == 'already_owned' || status == 'skipped';

  bool get needsInteractiveUser =>
      status == 'needs_login' || status == 'needs_user';

  factory AutoClaimStepResult.fromJsResult(dynamic raw) {
    var cleaned = (raw ?? '').toString().trim();
    if (cleaned.startsWith('"') && cleaned.endsWith('"')) {
      try {
        cleaned = jsonDecode(cleaned) as String;
      } catch (_) {}
    }
    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) {
        return AutoClaimStepResult(
          status: decoded['status']?.toString() ?? 'working',
          step: decoded['step']?.toString() ?? 'Checking claim page...',
          storeDetected: decoded['storeDetected']?.toString() ?? 'unknown',
          didAction: decoded['didAction'] == true,
        );
      }
    } catch (_) {}
    return const AutoClaimStepResult(
      status: 'working',
      step: 'Loading store page...',
    );
  }
}

/// Self-contained browser automation scripts modeled on Free Game Claimer for
/// Epic Games, Steam, GOG, Itch.io, IndieGala, and Prime Gaming (Amazon Luna).
class AutoClaimScripts {
  AutoClaimScripts._();

  static String evaluateClaimStepJs({
    required String dropId,
    required StorePlatform hintStore,
  }) {
    final encodedDropId = jsonEncode(dropId);
    final encodedStore = jsonEncode(hintStore.name);

    return '''
(function() {
  try {
    var DROP_ID = $encodedDropId;
    var HINT_STORE = $encodedStore;
    window.__aureonAuto = window.__aureonAuto || {};
    var stKey = '__aureonAuto_' + DROP_ID;
    var defaultSt = {
      tick: 0,
      ownedAtGet: 0,
      clickedGet: false,
      clickedGetAt: 0,
      freeOrderReadyTicks: 0,
      clickedFreeOrder: false,
      clickedFreeOrderAt: 0,
      clickedConsent: false,
      sawCaptcha: false,
      steamFetchState: 'none',
      steamClickedAge: false,
      gogApiState: 'none',
      gogClickedCart: false,
      gogClickedCheckout: false,
      itchCanonicalUrl: '',
      itchPurchaseTicks: 0,
      itchDownloadTicks: 0,
      itchPostClaimTicks: 0,
      itchVerifyTicks: 0,
      itchClickedBuy: false,
      itchClickedBypass: false,
      itchClickedClaim: false,
      itchVerifiedReloaded: false,
      indieGalaState: 'none',
      indieGalaClickedAt: 0,
      primeClickedClaim: false,
      genericClicked: false
    };
    var st = window.__aureonAuto[DROP_ID];
    if (!st) {
      st = {};
      try {
        var savedRaw = window.sessionStorage ? window.sessionStorage.getItem(stKey) : null;
        if (savedRaw) {
          var parsedSaved = JSON.parse(savedRaw);
          if (parsedSaved &&
              typeof parsedSaved === 'object' &&
              (!parsedSaved.savedAt || (Date.now() - Number(parsedSaved.savedAt)) < 90000)) {
            for (var sk in parsedSaved) {
              if (Object.prototype.hasOwnProperty.call(parsedSaved, sk)) {
                st[sk] = parsedSaved[sk];
              }
            }
          }
        }
      } catch (_) {}
      for (var dk in defaultSt) {
        if (!Object.prototype.hasOwnProperty.call(st, dk)) {
          st[dk] = defaultSt[dk];
        }
      }
      window.__aureonAuto[DROP_ID] = st;
    }
    st.tick++;

    var href = (window.location.href || '');
    var hrefLower = href.toLowerCase();
    var host = (window.location.hostname || '').toLowerCase();
    var titleLower = (document.title || '').toLowerCase();

    function out(status, step, storeDetected, didAction) {
      try {
        if (window.sessionStorage) {
          if (status === 'claimed' || status === 'already_owned' || status === 'skipped') {
            window.sessionStorage.removeItem(stKey);
          } else {
            st.savedAt = Date.now();
            window.sessionStorage.setItem(stKey, JSON.stringify(st));
          }
        }
      } catch (_) {}
      return JSON.stringify({
        status: status,
        step: step,
        storeDetected: storeDetected || HINT_STORE,
        didAction: Boolean(didAction)
      });
    }

    function norm(s) {
      return String(s || '').replace(/\\s+/g, ' ').trim();
    }

    function realClick(el) {
      if (!el) return;
      try { el.scrollIntoView({ block: 'center', behavior: 'instant' }); } catch (_) {}
      try {
        el.dispatchEvent(new MouseEvent('mousedown', { bubbles: true, cancelable: true, view: window }));
        el.dispatchEvent(new MouseEvent('mouseup', { bubbles: true, cancelable: true, view: window }));
        el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, view: window }));
      } catch (_) {
        try { if (typeof el.click === 'function') el.click(); } catch (__) {}
      }
    }

    function isVisibleEl(el) {
      if (!el) return false;
      try {
        var cs = el.ownerDocument.defaultView.getComputedStyle(el);
        if (!cs || cs.display === 'none' || cs.visibility === 'hidden' || Number(cs.opacity) === 0) return false;
        var rect = el.getBoundingClientRect();
        return rect.width > 0 && rect.height > 0;
      } catch (_) {
        return true;
      }
    }

    function renderedTextLower(doc) {
      try {
        if (!doc || !doc.body) return '';
        return (doc.body.innerText || doc.body.textContent || '').toLowerCase();
      } catch (_) {
        return '';
      }
    }

    function collectSameOriginDocs(rootDoc, acc, blockedOut, depth) {
      if (!rootDoc || depth > 4) return;
      if (acc.indexOf(rootDoc) === -1) acc.push(rootDoc);
      var frames = rootDoc.querySelectorAll('iframe');
      for (var i = 0; i < frames.length; i++) {
        var f = frames[i];
        try {
          var fDoc = f.contentDocument || (f.contentWindow && f.contentWindow.document);
          if (fDoc && fDoc.body && (fDoc.location.protocol === 'http:' || fDoc.location.protocol === 'https:')) {
            collectSameOriginDocs(fDoc, acc, blockedOut, depth + 1);
          }
        } catch (_) {
          var rect = f.getBoundingClientRect();
          if (rect.width > 80 && rect.height > 80) {
            blockedOut.push(f);
          }
        }
      }
    }

    function hasVisibleCaptcha(roots) {
      for (var r = 0; r < roots.length; r++) {
        var frames = roots[r].querySelectorAll(
          'iframe[src*="hcaptcha.com"], iframe[src*="arkoselabs"], iframe[src*="challenges.cloudflare"], iframe[src*="recaptcha"]'
        );
        for (var i = 0; i < frames.length; i++) {
          var fr = frames[i];
          var rect = fr.getBoundingClientRect();
          var cs = fr.ownerDocument.defaultView.getComputedStyle(fr);
          if (rect.width > 20 && rect.height > 20 && cs.visibility !== 'hidden' && cs.display !== 'none') {
            return true;
          }
        }
      }
      return false;
    }

    if (hrefLower.indexOf('gamerpower.com') !== -1) {
      var gpRedirect = document.querySelector('a.btn-success, a[href*="/open/"], a[rel*="noopener"][target="_blank"]');
      if (gpRedirect && gpRedirect.href && gpRedirect.href.toLowerCase().indexOf('gamerpower.com') === -1) {
        window.location.href = gpRedirect.href;
        return out('working', 'Following direct store giveaway link...', HINT_STORE, true);
      }
      return out('working', 'Resolving giveaway redirect...', HINT_STORE, false);
    }

    // -----------------------------------------------------------------------
    // 0. UNIVERSAL 404 / ENDED / REGION-LOCKED GIVEAWAY FAST SKIP
    // -----------------------------------------------------------------------
    if (st.tick >= 2) {
      var bodyAvail = renderedTextLower(document);
      var is404Title = /\\b404\\b/.test(titleLower) ||
          titleLower.indexOf('page not found') !== -1 ||
          titleLower.indexOf('error 404') !== -1;
      var is404Body = bodyAvail.length > 0 && bodyAvail.length < 2500 && (
          bodyAvail.indexOf('page not found') !== -1 ||
          bodyAvail.indexOf('error 404') !== -1 ||
          bodyAvail.indexOf("couldn't find that page") !== -1 ||
          bodyAvail.indexOf('could not find that page') !== -1
      );
      var isExpiredOffer = bodyAvail.indexOf('this giveaway has ended') !== -1 ||
          bodyAvail.indexOf('giveaway has ended') !== -1 ||
          bodyAvail.indexOf('offer has ended') !== -1 ||
          bodyAvail.indexOf('no longer available in your region') !== -1 ||
          bodyAvail.indexOf('not available in your region') !== -1 ||
          bodyAvail.indexOf('currently unavailable in your country') !== -1;
      if (hrefLower.indexOf('/404') !== -1 || is404Title || is404Body || isExpiredOffer) {
        return out('skipped', 'Offer unavailable, ended, or 404 in region', HINT_STORE, false);
      }
    }

    // -----------------------------------------------------------------------
    // 1. EPIC GAMES STORE (Full DOM + same-origin checkout iframe loop)
    // -----------------------------------------------------------------------
    if (host.indexOf('epicgames.com') !== -1) {
      var roots = [];
      var blockedIframes = [];
      collectSameOriginDocs(document, roots, blockedIframes, 0);
      var subFrames = roots.filter(function(d) { return d !== document; });

      if (/^just a moment/i.test(titleLower) ||
          document.querySelector('.cf_challenge_container, #challenge-form, #challenge-running')) {
        return out('needs_user', 'Complete Epic security check to resume', 'epic', false);
      }

      if (hrefLower.indexOf('/id/login') !== -1 || hrefLower.indexOf('/login') !== -1) {
        return out('needs_login', 'Sign in to Epic Games — claiming resumes automatically', 'epic', false);
      }

      if (hasVisibleCaptcha(roots)) {
        st.sawCaptcha = true;
        return out('needs_user', 'Solve verification check below — auto-claim resumes', 'epic', false);
      }
      if (st.sawCaptcha) {
        st.sawCaptcha = false;
        st.clickedFreeOrder = false;
        st.freeOrderReadyTicks = 0;
      }

      var EPIC_GET_LABELS = [
        'get', 'اقتناء', 'holen', 'obtener', 'obtenir', 'ottieni', '入手', '받기',
        'zdobądź', 'obter', 'получить', 'ดาวน์โหลด', 'al', '获取', '獲取'
      ];
      var EPIC_OWNED_LABELS = [
        'in library', 'owned', 'في المكتبة', 'in der bibliothek', 'in bibliothek',
        'en la biblioteca', 'en biblioteca', 'dans la bibliothèque', 'nella libreria',
        'ライブラリに所有', '라이브러리에 있음', 'w bibliotece', 'na biblioteca',
        'в библиотеке', 'ในไลบรารี', 'kütüphanede', '已在库中', '在收藏庫中'
      ];
      var EPIC_FREE_ORDER_LABELS = [
        'add to library', 'أضف إلى المكتبة', 'zur bibliothek hinzufügen',
        'añadir a la biblioteca', 'agregar a la biblioteca', 'ajouter à la bibliothèque',
        'aggiungi alla libreria', 'ライブラリに追加', '라이브러리에 추가',
        'dodaj do biblioteki', 'adicionar à biblioteca', 'добавить в библиотеку',
        'เพิ่มไปยังไลบรารี', 'kütüphaneye ekle', '添加到库', '新增至收藏庫'
      ];
      var EPIC_BUY_NOW_LABELS = [
        'buy now', 'اشترِ الآن', 'jetzt kaufen', 'comprar ahora', 'cómpralo ya',
        'acheter', 'compra ora', '今すぐ購入', '지금 구매', 'kup teraz', 'compre agora',
        'купить сейчас', 'ซื้อเลยตอนนี้', 'hemen kap', '立即购买', '立即購買'
      ];
      var EPIC_CONTINUE_LABELS = [
        'continue', 'متابعة', 'weiter', 'continuar', 'continuer', 'continua',
        '続ける', '계속', 'kontynuuj', 'продолжить', 'ดำเนินการต่อ', 'devam et', '继续', '繼續'
      ];
      var EPIC_LOADING_LABELS = [
        'loading', 'wird geladen', 'cargando', 'chargement', 'caricamento in corso',
        'carregando', 'загрузка', 'กำลังโหลด', 'yükleniyor', '正在载入', '正在載入'
      ];

      function matchesAnyLabel(text, list) {
        var t = norm(text).toLowerCase();
        for (var i = 0; i < list.length; i++) {
          if (t === list[i]) return true;
        }
        return false;
      }

      // Extract dynamic localized checkout labels (add.to.library / pay.now / i.accept)
      var dynamicFreeLabel = null;
      var dynamicPayLabel = null;
      var dynamicAcceptLabel = null;
      for (var dIdx = 0; dIdx < roots.length; dIdx++) {
        var scripts = roots[dIdx].querySelectorAll('script:not([src])');
        for (var sIdx = 0; sIdx < scripts.length; sIdx++) {
          var sTxt = scripts[sIdx].textContent || '';
          if (sTxt.indexOf('add.to.library') === -1) continue;
          var mFree = sTxt.match(/"add\\.to\\.library"\\s*:\\s*"((?:[^"\\\\]|\\\\.)*)"/);
          if (mFree && mFree[1]) {
            try { dynamicFreeLabel = norm(JSON.parse('"' + mFree[1] + '"')).toLowerCase(); } catch (_) {}
          }
          var mPay = sTxt.match(/"pay\\.now"\\s*:\\s*"((?:[^"\\\\]|\\\\.)*)"/);
          if (mPay && mPay[1]) {
            try { dynamicPayLabel = norm(JSON.parse('"' + mPay[1] + '"')).toLowerCase(); } catch (_) {}
          }
          var mAcc = sTxt.match(/"i\\.accept"\\s*:\\s*"((?:[^"\\\\]|\\\\.)*)"/);
          if (mAcc && mAcc[1]) {
            try { dynamicAcceptLabel = norm(JSON.parse('"' + mAcc[1] + '"')).toLowerCase(); } catch (_) {}
          }
        }
      }
      if (dynamicFreeLabel && EPIC_FREE_ORDER_LABELS.indexOf(dynamicFreeLabel) === -1) {
        EPIC_FREE_ORDER_LABELS.push(dynamicFreeLabel);
      }

      function countOwnedButtons() {
        var ctaBtns = document.querySelectorAll('[data-testid="purchase-cta-button"], button[class*="_sidebarBuyButton_"]');
        var cnt = 0;
        for (var i = 0; i < ctaBtns.length; i++) {
          if (matchesAnyLabel(ctaBtns[i].textContent, EPIC_OWNED_LABELS)) cnt++;
        }
        return cnt;
      }

      var ownedNow = countOwnedButtons();

      // Check receipt / purchase completion across top doc and checkout frames
      var purchaseDone =
        hrefLower.indexOf('/thankyou') !== -1 ||
        hrefLower.indexOf('order-complete') !== -1 ||
        (st.clickedGet && ownedNow > st.ownedAtGet);

      if (!purchaseDone) {
        for (var rIdx = 0; rIdx < roots.length; rIdx++) {
          var r = roots[rIdx];
          if (r.querySelector('#launcher-onboard-install-prompt-title, #launcher-onboard-rewards-intro-title, #launcher-onboard-install-retry-title')) {
            purchaseDone = true;
            break;
          }
          var bodyTxt = renderedTextLower(r);
          if (bodyTxt.indexOf('thanks for your order') !== -1 ||
              bodyTxt.indexOf('thank you for your order') !== -1 ||
              bodyTxt.indexOf('thank you for buying') !== -1 ||
              bodyTxt.indexOf("it's all yours") !== -1 ||
              bodyTxt.indexOf('it\\u2019s all yours') !== -1 ||
              bodyTxt.indexOf('has been added to your library') !== -1 ||
              bodyTxt.indexOf('already in your library') !== -1 ||
              bodyTxt.indexOf('you already own') !== -1) {
            purchaseDone = true;
            break;
          }
        }
      }

      if (purchaseDone) {
        return out('claimed', 'Claimed straight into Epic Games Library ✓', 'epic', false);
      }

      // Check logged-out indicator on store page when not mid-checkout
      if (!st.clickedGet && subFrames.length === 0) {
        var loggedOutEl = document.querySelector('[data-testid="logged-out-button"], #user[data-signed-in="false"]');
        if (loggedOutEl && isVisibleEl(loggedOutEl)) {
          return out('needs_login', 'Sign in to Epic Games — auto-claim resumes', 'epic', false);
        }
      }

      // Handle content gate (age gate vs region/error gate)
      var gate = document.querySelector('section[data-testid="content-gate"]');
      if (gate) {
        var gTxt = (gate.getAttribute('aria-label') || '') + ' ' + (gate.textContent || '');
        var gLower = gTxt.toLowerCase();
        if (gLower.indexOf('unavailable in your platform or region') !== -1 ||
            gLower.indexOf('unavailable in your region') !== -1 ||
            gLower.indexOf('currently unavailable') !== -1) {
          return out('skipped', 'Unavailable in your region / platform on Epic', 'epic', false);
        }
        var ageSel = gate.querySelector('[data-testid="AgeSelect"] select, select[name="year"]');
        if (ageSel && ageSel.options && ageSel.options.length > 1) {
          for (var optI = 0; optI < ageSel.options.length; optI++) {
            if (ageSel.options[optI].value === '1990') {
              ageSel.value = '1990';
              ageSel.dispatchEvent(new Event('change', { bubbles: true }));
              break;
            }
          }
        }
        var gateBtns = gate.querySelectorAll('button');
        for (var gb = 0; gb < gateBtns.length; gb++) {
          if (!gateBtns[gb].disabled && matchesAnyLabel(gateBtns[gb].textContent, EPIC_CONTINUE_LABELS)) {
            realClick(gateBtns[gb]);
            return out('working', 'Passing Epic age / content gate...', 'epic', true);
          }
        }
      }

      // Dismiss "Device not supported" / EULA "Accept" modals
      for (var dRoot = 0; dRoot < roots.length; dRoot++) {
        var dialogs = roots[dRoot].querySelectorAll('[role="dialog"]');
        for (var dl = 0; dl < dialogs.length; dl++) {
          var dTxt = (dialogs[dl].textContent || '').toLowerCase();
          if (dTxt.indexOf('not supported') !== -1 || dTxt.indexOf('not compatible') !== -1) {
            var dBtns = dialogs[dl].querySelectorAll('button');
            for (var db = 0; db < dBtns.length; db++) {
              if (!dBtns[db].disabled && matchesAnyLabel(dBtns[db].textContent, EPIC_CONTINUE_LABELS)) {
                realClick(dBtns[db]);
                return out('working', 'Dismissing compatibility dialog...', 'epic', true);
              }
            }
          }
          var agreeInput = dialogs[dl].querySelector('input#agree[type="checkbox"]');
          if (agreeInput && !agreeInput.checked) {
            realClick(agreeInput);
            return out('working', 'Accepting Epic license agreement...', 'epic', true);
          }
          if (agreeInput && agreeInput.checked) {
            var accBtns = dialogs[dl].querySelectorAll('button');
            for (var ab = 0; ab < accBtns.length; ab++) {
              if (!accBtns[ab].disabled && norm(accBtns[ab].textContent).toLowerCase() === 'accept') {
                realClick(accBtns[ab]);
                return out('working', 'Continuing past EULA dialog...', 'epic', true);
              }
            }
          }
        }
      }

      // Inspect checkout containers: same-origin iframes PLUS #webPurchaseContainer / [role="dialog"]
      var checkoutContainers = subFrames.slice();
      var webContainer = document.querySelector('#webPurchaseContainer');
      if (webContainer) checkoutContainers.push(webContainer);
      var topDialogs = document.querySelectorAll('[role="dialog"]');
      for (var td = 0; td < topDialogs.length; td++) {
        if (checkoutContainers.indexOf(topDialogs[td]) === -1) {
          checkoutContainers.push(topDialogs[td]);
        }
      }

      function isPaidOrderButtonText(txt) {
        var t = norm(txt).toLowerCase();
        if (!t) return false;
        if (dynamicPayLabel && t === dynamicPayLabel) return true;
        return /^(place (your )?order|complete order|pay( now| .*\\d)?|(complete |confirm )?purchase)\$/.test(t);
      }

      function hasNonZeroCheckoutTotal(containerList) {
        for (var c = 0; c < containerList.length; c++) {
          var allEls = containerList[c].querySelectorAll('*');
          for (var e = 0; e < allEls.length; e++) {
            var el = allEls[e];
            if (el.children.length > 0) continue;
            var lbl = norm(el.textContent).toLowerCase();
            if (lbl === 'total' || lbl === 'order total' || lbl === 'total:' || lbl === 'order total:') {
              var parent = el.parentElement;
              for (var depth = 0; parent && depth < 4; depth++, parent = parent.parentElement) {
                var rest = norm((parent.innerText || parent.textContent || '').replace(norm(el.textContent), '')).toLowerCase();
                if (!rest) continue;
                if (/\\bfree\\b|gratis|gratuit|kostenlos|무료|無料|бесплатно/.test(rest)) break;
                var nums = rest.match(/\\d[\\d.,]*/g);
                if (nums && nums.length === 1) {
                  var digits = nums[0].replace(/\\D/g, '');
                  if (!/^0+\$/.test(digits)) return rest;
                }
                break;
              }
            }
          }
        }
        return null;
      }

      if (checkoutContainers.length > 0) {
        var paidTotalSeen = hasNonZeroCheckoutTotal(checkoutContainers);
        var paidBtnSeen = null;
        var freeBtn = null;
        var consentBtn = null;

        for (var cc = 0; cc < checkoutContainers.length; cc++) {
          var btns = checkoutContainers[cc].querySelectorAll('button');
          for (var bi = 0; bi < btns.length; bi++) {
            var btn = btns[bi];
            var bTxt = norm(btn.textContent).toLowerCase();
            if (!bTxt) continue;
            if (isPaidOrderButtonText(bTxt)) {
              paidBtnSeen = bTxt;
            }
            if (!btn.disabled && matchesAnyLabel(bTxt, EPIC_FREE_ORDER_LABELS) && !freeBtn) {
              freeBtn = btn;
            }
            if (!btn.disabled &&
                (bTxt === 'i accept' || (dynamicAcceptLabel && bTxt === dynamicAcceptLabel)) &&
                !consentBtn) {
              consentBtn = btn;
            }
          }
        }

        if (st.clickedFreeOrder && (paidBtnSeen || paidTotalSeen)) {
          return out('skipped', 'Epic checkout showed a non-zero charge — aborted safely', 'epic', false);
        }

        if (!paidBtnSeen && !paidTotalSeen && freeBtn && !st.clickedFreeOrder) {
          st.freeOrderReadyTicks++;
          if (st.freeOrderReadyTicks >= 1) {
            st.clickedFreeOrder = true;
            st.clickedFreeOrderAt = Date.now();
            realClick(freeBtn);
            return out('working', 'Confirming ₹0.00 order (Add to library)...', 'epic', true);
          }
        }

        if (st.clickedFreeOrder && consentBtn && !st.clickedConsent) {
          st.clickedConsent = true;
          realClick(consentBtn);
          return out('working', 'Accepting order terms (I Accept)...', 'epic', true);
        }

        if (st.clickedFreeOrder) {
          return out('working', 'Waiting for Epic receipt confirmation...', 'epic', false);
        }
      }

      if (st.clickedGet && blockedIframes.length > 0 && Date.now() - st.clickedGetAt > 6500 && !st.clickedFreeOrder) {
        return out('needs_user', 'Tap Add to library below — Aureon auto-confirms receipt', 'epic', false);
      }

      // Click primary "Get" button on product page
      var primaryBtn = document.querySelector('[data-testid="purchase-cta-button"], button[class*="_sidebarBuyButton_"]');
      if (primaryBtn) {
        var pTxt = norm(primaryBtn.textContent).toLowerCase();
        if (!pTxt || matchesAnyLabel(pTxt, EPIC_LOADING_LABELS)) {
          return out('working', 'Checking Epic ownership status...', 'epic', false);
        }
        if (matchesAnyLabel(pTxt, EPIC_OWNED_LABELS) && !st.clickedGet) {
          return out('already_owned', 'Already in your Epic Games Library ✓', 'epic', false);
        }
        if (matchesAnyLabel(pTxt, EPIC_BUY_NOW_LABELS) && !st.clickedGet) {
          return out('skipped', 'Offer is priced (Buy Now) — not free', 'epic', false);
        }
        if (matchesAnyLabel(pTxt, EPIC_GET_LABELS) && !st.clickedGet && !primaryBtn.disabled) {
          st.ownedAtGet = ownedNow;
          st.clickedGet = true;
          st.clickedGetAt = Date.now();
          realClick(primaryBtn);
          return out('working', 'Clicked Get — opening free checkout...', 'epic', true);
        }
      }

      return out('working', st.clickedGet ? 'Loading Epic checkout dialog...' : 'Loading Epic Store page...', 'epic', false);
    }

    // -----------------------------------------------------------------------
    // 2. STEAM STORE (Age Check bypass + Main-World AddFreeLicense fetch)
    // -----------------------------------------------------------------------
    if (host.indexOf('steampowered.com') !== -1 || host.indexOf('steamcommunity.com') !== -1) {
      if (hrefLower.indexOf('/login') !== -1) {
        return out('needs_login', 'Sign in to Steam — auto-claim resumes', 'steam', false);
      }

      if (/\\/agecheck\\/(app|sub|bundle)\\/\\d+/i.test(hrefLower)) {
        var viewBtn = document.querySelector('#view_product_page_btn');
        if (viewBtn && !st.steamClickedAge) {
          st.steamClickedAge = true;
          var yr = document.getElementById('ageYear');
          if (yr && yr.tagName === 'SELECT') {
            yr.value = '1990';
            yr.dispatchEvent(new Event('change', { bubbles: true }));
          }
          var dy = document.getElementById('ageDay');
          if (dy && dy.tagName === 'SELECT') dy.value = '1';
          realClick(viewBtn);
          return out('working', 'Answering Steam age gate...', 'steam', true);
        }
        return out('working', 'Loading Steam product page...', 'steam', false);
      }

      var bTxtSteam = renderedTextLower(document);
      if (document.querySelector('.ds_owned_flag, .game_area_already_owned') ||
          bTxtSteam.indexOf('is already in your steam library') !== -1 ||
          bTxtSteam.indexOf('already in your steam library') !== -1) {
        return out('already_owned', 'Already in your Steam Library ✓', 'steam', false);
      }
      if (bTxtSteam.indexOf('has been added to your account') !== -1 ||
          bTxtSteam.indexOf('your account now has') !== -1) {
        return out('claimed', 'Claimed straight into your Steam account ✓', 'steam', false);
      }

      if (st.steamFetchState === 'claimed') {
        return out('claimed', 'Claimed straight into your Steam account ✓', 'steam', false);
      }
      if (st.steamFetchState === 'already') {
        return out('already_owned', 'Already in your Steam Library ✓', 'steam', false);
      }
      if (st.steamFetchState === 'signed_out') {
        return out('needs_login', 'Sign in to Steam to add free license', 'steam', false);
      }

      if (st.steamFetchState === 'none') {
        var forms = document.querySelectorAll('form[name^="add_to_cart_"]');
        var targetForm = null;
        for (var fi = 0; fi < forms.length; fi++) {
          var act = forms[fi].getAttribute('action') || '';
          if (act.indexOf('/freelicense/') !== -1 ||
              act.indexOf('/checkout/addfreelicense') !== -1) {
            targetForm = forms[fi];
            break;
          }
        }
        if (!targetForm) {
          var boxes = document.querySelectorAll('div.game_area_purchase_game');
          for (var bx = 0; bx < boxes.length; bx++) {
            var disc = boxes[bx].querySelector('div.discount_pct');
            if (disc && norm(disc.textContent) === '-100%') {
              var freeAnchor = boxes[bx].querySelector('div.btn_addtocart a[href*="addToCart"]');
              if (freeAnchor) {
                var subMatch = (freeAnchor.getAttribute('href') || '').match(/addToCart\\(\\s*(\\d+)\\s*\\)/i);
                if (subMatch && subMatch[1]) {
                  targetForm = document.querySelector('form[name="add_to_cart_' + subMatch[1] + '"]');
                  break;
                }
              }
            }
          }
        }

        if (targetForm) {
          var rawAction = targetForm.getAttribute('action') || '';
          try {
            var parsedAct = new URL(rawAction, document.baseURI);
            if (parsedAct.origin === 'https://store.steampowered.com' &&
                (parsedAct.pathname.indexOf('/freelicense/') === 0 ||
                 parsedAct.pathname.indexOf('/checkout/addfreelicense') === 0)) {
              st.steamFetchState = 'pending';
              var bodyParams = new URLSearchParams();
              var fd = new FormData(targetForm);
              fd.forEach(function(val, key) {
                if (typeof val === 'string') bodyParams.append(key, val);
              });
              fetch(parsedAct.href, {
                method: 'POST',
                body: bodyParams,
                credentials: 'same-origin'
              }).then(function(resp) {
                if (resp.redirected && resp.url.indexOf('/login') !== -1) {
                  st.steamFetchState = 'signed_out';
                  return;
                }
                return resp.text().then(function(txt) {
                  var lower = String(txt || '').toLowerCase();
                  if (lower.indexOf('already') !== -1) {
                    st.steamFetchState = 'already';
                  } else if (resp.ok) {
                    st.steamFetchState = 'claimed';
                  } else {
                    st.steamFetchState = 'failed';
                  }
                });
              }).catch(function() {
                st.steamFetchState = 'failed';
              });
              return out('working', 'Adding free license to Steam account...', 'steam', true);
            }
          } catch (_) {}
        }

        if (st.tick > 6) {
          return out('skipped', 'Steam 100% giveaway form not active', 'steam', false);
        }
      }

      return out('working', 'Adding license on Steam...', 'steam', false);
    }

    // -----------------------------------------------------------------------
    // 3. GOG.COM (First-party /giveaway/claim + Game page free promo checkout)
    // -----------------------------------------------------------------------
    if (host.indexOf('gog.com') !== -1) {
      if (host.indexOf('login.gog.com') !== -1 || hrefLower.indexOf('/login') !== -1) {
        return out('needs_login', 'Sign in to GOG.com — auto-claim resumes', 'gog', false);
      }

      if (st.gogApiState === 'claimed') {
        return out('claimed', 'Claimed directly into your GOG.com library ✓', 'gog', false);
      }
      if (st.gogApiState === 'already') {
        return out('already_owned', 'Already in your GOG.com library ✓', 'gog', false);
      }

      if (st.gogApiState === 'none') {
        st.gogApiState = 'pending';
        fetch('https://www.gog.com/giveaway/claim', {
          method: 'GET',
          credentials: 'include',
          headers: { 'Accept': 'application/json' }
        }).then(function(resp) {
          if (resp.status === 401 || resp.status === 403) {
            st.gogApiState = 'unauthorized';
            return;
          }
          if (resp.status === 404) {
            st.gogApiState = 'not_giveaway';
            return;
          }
          return resp.text().then(function(txt) {
            var low = norm(txt).toLowerCase();
            if (resp.ok && (low === '{}' || low === '' || low.indexOf('success') !== -1)) {
              st.gogApiState = 'claimed';
            } else if (low.indexOf('already') !== -1) {
              st.gogApiState = 'already';
            } else {
              st.gogApiState = 'not_giveaway';
            }
          });
        }).catch(function() {
          st.gogApiState = 'not_giveaway';
        });
        return out('working', 'Claiming GOG.com giveaway...', 'gog', true);
      }

      if (st.gogApiState === 'pending') {
        return out('working', 'Waiting for GOG.com claim response...', 'gog', false);
      }

      if (st.gogApiState === 'unauthorized') {
        var signBtn = document.querySelector('#menuUsername, .menu-username');
        if (!signBtn) {
          return out('needs_login', 'Sign in to GOG.com — auto-claim resumes', 'gog', false);
        }
      }

      var gogBody = renderedTextLower(document);
      if (gogBody.indexOf('already in your library') !== -1 ||
          gogBody.indexOf('this product is in your library') !== -1 ||
          gogBody.indexOf('in library') !== -1 && document.querySelector('.product-actions-body')) {
        return out('already_owned', 'Already in your GOG.com library ✓', 'gog', false);
      }

      var bannerBtn = document.querySelector('.giveaway-banner__button, [ng-click*="claim"], a[href*="/giveaway/claim"]');
      if (bannerBtn && isVisibleEl(bannerBtn)) {
        realClick(bannerBtn);
        return out('working', 'Claiming GOG giveaway banner...', 'gog', true);
      }

      if (!st.gogClickedCart) {
        var addCart = document.querySelector('button.cart-button, [selenium-id="addToCartButton"], [ng-click*="addToCart"]');
        var priceEl = document.querySelector('.product-actions-price__final-amount, [selenium-id="productPrice"]');
        var priceTxt = priceEl ? norm(priceEl.textContent).toLowerCase() : '';
        var isFreeProduct = (priceTxt === '0.00' || priceTxt === '0' || priceTxt.indexOf('free') !== -1 ||
            (addCart && norm(addCart.textContent).toLowerCase().indexOf('free') !== -1));
        if (addCart && isFreeProduct && !addCart.disabled) {
          st.gogClickedCart = true;
          realClick(addCart);
          return out('working', 'Adding ₹0 GOG promo to cart...', 'gog', true);
        }
      }

      return out('working', 'Completing GOG claim...', 'gog', false);
    }

    // -----------------------------------------------------------------------
    // 4. ITCH.IO (3-step checkout: Game -> /purchase -> /download Claim -> Banner Verify)
    // -----------------------------------------------------------------------
    if (host.indexOf('itch.io') !== -1) {
      if (/^just a moment/i.test(titleLower) ||
          document.querySelector('.cf_challenge_container, #challenge-form, #challenge-running, iframe[src*="challenges.cloudflare"], iframe[src*="turnstile"]')) {
        return out('needs_user', 'Complete itch.io security check below — auto-claim resumes', 'itch', false);
      }

      if (hrefLower.indexOf('/login') !== -1 ||
          hrefLower.indexOf('/register') !== -1 ||
          hrefLower.indexOf('/user/login') !== -1) {
        return out('needs_login', 'Sign in to itch.io so claimed games save to your library', 'itch', false);
      }

      var itchPathSegs = (window.location.pathname || '/').replace(/^\\/+|\\/+\\\$/g, '').split('/');
      var itchCanonical = (itchPathSegs.length >= 1 && itchPathSegs[0])
          ? (window.location.origin + '/' + itchPathSegs[0])
          : '';
      var isPurchasePage = hrefLower.indexOf('/purchase') !== -1;
      var isDownloadPage = hrefLower.indexOf('/download') !== -1;
      if (!st.itchCanonicalUrl &&
          itchCanonical &&
          !isPurchasePage &&
          !isDownloadPage &&
          itchPathSegs[0] !== 'login' &&
          itchPathSegs[0] !== 'register' &&
          itchPathSegs[0] !== 'my-purchases') {
        st.itchCanonicalUrl = itchCanonical;
      }

      // Strictly verify ownership via itch.io's actual ownership banner (never "in your collection" or bare /download URL)
      var ownedBanner = document.querySelector('.purchase_banner, .ownership_reason');
      if (ownedBanner && isVisibleEl(ownedBanner)) {
        if (st.itchClickedClaim || st.itchVerifiedReloaded) {
          return out('claimed', 'Claimed & verified in your itch.io library ✓', 'itch', false);
        }
        return out('already_owned', 'Already in your itch.io library ✓', 'itch', false);
      }

      // Reliable signed-out detection via actual navbar hrefs (/logout vs /login)
      var itchNavLinks = document.querySelectorAll('a[href]');
      var hasItchLogout = false;
      var hasItchLogin = false;
      for (var ia = 0; ia < itchNavLinks.length; ia++) {
        var ah = (itchNavLinks[ia].getAttribute('href') || '').toLowerCase();
        if (ah.indexOf('/logout') !== -1) hasItchLogout = true;
        if (ah.indexOf('/login') !== -1) hasItchLogin = true;
      }
      if (!hasItchLogout && hasItchLogin && st.tick >= 2) {
        return out('needs_login', 'Sign in to itch.io so claimed games save to your library', 'itch', false);
      }

      // Find genuine final "Claim" control (never "Download or claim" buy_btn or "Add to collection")
      function findItchFinalClaimControl() {
        var direct = document.querySelectorAll(
          'a.claim_to_account_btn, button.claim_to_account_btn, a.claim_btn, button.claim_btn, form[action*="/claim"] button[type="submit"], form[action*="/claim"] input[type="submit"]'
        );
        for (var d1 = 0; d1 < direct.length; d1++) {
          if (isVisibleEl(direct[d1]) && !direct[d1].disabled) {
            return direct[d1];
          }
        }
        var allCtas = document.querySelectorAll('a, button, input[type="submit"]');
        for (var d2 = 0; d2 < allCtas.length; d2++) {
          var cand = allCtas[d2];
          if (!isVisibleEl(cand) || cand.disabled) continue;
          if (cand.querySelectorAll('a, button').length > 0) continue;
          var cls = String(cand.className || '').toLowerCase();
          if (cls.indexOf('buy_btn') !== -1 || cls.indexOf('collection') !== -1) continue;
          var lbl = norm(cand.tagName === 'INPUT' ? cand.value : cand.textContent).toLowerCase();
          if (/^claim(\\s+(game|this\\s+game|to\\s+account))?\$/.test(lbl)) {
            return cand;
          }
        }
        return null;
      }

      var claimControl = findItchFinalClaimControl();
      if (claimControl && !st.itchClickedClaim) {
        var cHref = String(claimControl.getAttribute('href') || '').toLowerCase();
        var cCls = String(claimControl.className || '').toLowerCase();
        if (cHref.indexOf('/login') !== -1 || cCls.indexOf('login') !== -1) {
          return out('needs_login', 'Sign in to itch.io to save this game to your library', 'itch', false);
        }
        st.itchClickedClaim = true;
        st.itchPostClaimTicks = 0;
        realClick(claimControl);
        return out('working', 'Claiming game into your itch.io library...', 'itch', true);
      }

      // Step C: On /download/... after clicking Claim, reload canonical page to verify .purchase_banner
      if (isDownloadPage) {
        if (st.itchClickedClaim) {
          st.itchPostClaimTicks++;
          if (st.itchPostClaimTicks >= 3 && !st.itchVerifiedReloaded && (st.itchCanonicalUrl || itchCanonical)) {
            st.itchVerifiedReloaded = true;
            window.location.href = st.itchCanonicalUrl || itchCanonical;
            return out('working', 'Verifying game inside your itch.io library...', 'itch', true);
          }
          return out('working', 'Confirming itch.io claim...', 'itch', false);
        }

        st.itchDownloadTicks++;
        if (st.itchDownloadTicks >= 6) {
          if (!st.itchVerifiedReloaded && (st.itchCanonicalUrl || itchCanonical)) {
            st.itchVerifiedReloaded = true;
            window.location.href = st.itchCanonicalUrl || itchCanonical;
            return out('working', 'Checking if giveaway saved to your itch.io library...', 'itch', true);
          }
          return out('skipped', 'Itch.io giveaway is download-only (author disabled Add to Library)', 'itch', false);
        }
        return out('working', 'Inspecting itch.io download claim options...', 'itch', false);
      }

      // Step B: On /purchase -> click a.direct_download_btn ("No thanks, just take me to the downloads")
      if (isPurchasePage) {
        st.itchPurchaseTicks++;
        var directDl = document.querySelector('a.direct_download_btn, .direct_download_btn');
        if (!directDl) {
          var pLinks = document.querySelectorAll('a, button');
          for (var pl = 0; pl < pLinks.length; pl++) {
            var pTxt = norm(pLinks[pl].textContent).toLowerCase();
            if (/^no thanks,?\\s*(just\\s*)?take me to/.test(pTxt) && isVisibleEl(pLinks[pl])) {
              directDl = pLinks[pl];
              break;
            }
          }
        }
        if (directDl && isVisibleEl(directDl)) {
          if (!st.itchClickedBypass) {
            st.itchClickedBypass = true;
            realClick(directDl);
            return out('working', 'Proceeding to itch.io free claim page...', 'itch', true);
          }
          return out('working', 'Loading free itch.io claim page...', 'itch', false);
        }
        if (st.itchPurchaseTicks >= 6) {
          return out('skipped', 'Itch.io offer is priced (100% free checkout unavailable)', 'itch', false);
        }
        return out('working', 'Checking itch.io checkout options...', 'itch', false);
      }

      // Step D fallback: Reloaded canonical page after claim, verify banner
      if (st.itchVerifiedReloaded) {
        st.itchVerifyTicks++;
        if (st.itchVerifyTicks >= 4) {
          return out('skipped', 'Itch.io did not add this giveaway to Things You Own (download-only or expired)', 'itch', false);
        }
        return out('working', 'Verifying ownership banner on itch.io...', 'itch', false);
      }

      // Step A: Canonical game page -> click buy_btn unless strictly paid
      var buyBtn = document.querySelector('a.buy_btn[href], a.button.buy_btn[href], button.buy_btn, .buy_row a.buy_btn');
      if (buyBtn && isVisibleEl(buyBtn) && !st.itchClickedBuy) {
        var bTxt = norm(buyBtn.textContent).toLowerCase();
        var bodyItch = renderedTextLower(document);
        var hasFreeSignal = bodyItch.indexOf('100% off') !== -1 ||
            bodyItch.indexOf('-100%') !== -1 ||
            bodyItch.indexOf('\\x240.00') !== -1 ||
            bodyItch.indexOf('download or claim') !== -1 ||
            bTxt.indexOf('download') !== -1 ||
            bTxt.indexOf('claim') !== -1;
        if (!hasFreeSignal && /\\bbuy\\b/.test(bTxt)) {
          return out('skipped', 'Itch.io 100% sale ended — now priced', 'itch', false);
        }
        st.itchClickedBuy = true;
        st.itchPurchaseTicks = 0;
        realClick(buyBtn);
        return out('working', 'Opening itch.io claim flow...', 'itch', true);
      }

      if (st.tick > 18 && !st.itchClickedBuy && !st.itchClickedClaim) {
        return out('skipped', 'Itch.io free claim button unavailable on page', 'itch', false);
      }

      return out('working', 'Loading itch.io store page...', 'itch', false);
    }

    // -----------------------------------------------------------------------
    // 5. INDIEGALA (Direct "ADD TO LIBRARY" DOM claim + reload verification)
    // -----------------------------------------------------------------------
    if (host.indexOf('indiegala.com') !== -1) {
      if (/^just a moment/i.test(titleLower) ||
          document.querySelector('.cf_challenge_container, #challenge-form, #challenge-running, iframe[src*="challenges.cloudflare"], iframe[src*="turnstile"]')) {
        return out('needs_user', 'Complete IndieGala security check below — auto-claim resumes', 'indiegala', false);
      }
      if (hrefLower.indexOf('/login') !== -1 || document.querySelector('input[name="password"]')) {
        return out('needs_login', 'Sign in to IndieGala — auto-claim resumes', 'indiegala', false);
      }

      var igLinks = document.querySelectorAll('a[href]');
      var hasIgLogout = false;
      var hasIgLogin = false;
      for (var igi = 0; igi < igLinks.length; igi++) {
        var igHref = (igLinks[igi].getAttribute('href') || '').toLowerCase();
        if (igHref.indexOf('logout') !== -1) hasIgLogout = true;
        if (igHref.indexOf('/login') !== -1) hasIgLogin = true;
      }
      if (!hasIgLogout && hasIgLogin && st.tick >= 2) {
        return out('needs_login', 'Sign in to IndieGala — auto-claim resumes', 'indiegala', false);
      }

      var igAddBtn = null;
      var igCtas = document.querySelectorAll('a, button');
      for (var igb = 0; igb < igCtas.length; igb++) {
        var igEl = igCtas[igb];
        if (!isVisibleEl(igEl) || igEl.disabled) continue;
        if (/^add to library\$/i.test(norm(igEl.innerText || igEl.textContent))) {
          igAddBtn = igEl;
          break;
        }
      }

      var igBody = renderedTextLower(document);
      if (!igAddBtn && igBody.indexOf('just go to your library') !== -1) {
        if (st.indieGalaState === 'claimed' || st.indieGalaState === 'clicked_verify') {
          return out('claimed', 'Claimed & verified in your IndieGala library ✓', 'indiegala', false);
        }
        return out('already_owned', 'Already in your IndieGala library ✓', 'indiegala', false);
      }

      if (st.indieGalaState === 'claimed') {
        return out('claimed', 'Claimed straight into IndieGala library ✓', 'indiegala', false);
      }
      if (st.indieGalaState === 'already') {
        return out('already_owned', 'Already in your IndieGala library ✓', 'indiegala', false);
      }
      if (st.indieGalaState === 'login') {
        return out('needs_login', 'Sign in to IndieGala to claim', 'indiegala', false);
      }

      if (igAddBtn && st.indieGalaState === 'none') {
        st.indieGalaState = 'clicked_wait';
        st.indieGalaClickedAt = Date.now();
        realClick(igAddBtn);
        return out('working', 'Clicking Add to Library on IndieGala...', 'indiegala', true);
      }

      if (st.indieGalaState === 'clicked_wait') {
        if (igBody.indexOf('added!') !== -1 || Date.now() - st.indieGalaClickedAt > 3500) {
          st.indieGalaState = 'clicked_verify';
          window.location.reload();
          return out('working', 'Verifying game in IndieGala library...', 'indiegala', true);
        }
        return out('working', 'Adding IndieGala freebie to library...', 'indiegala', false);
      }

      if (st.indieGalaState === 'clicked_verify') {
        if (st.tick > 18) {
          return out('skipped', 'IndieGala did not confirm ownership after Add to Library', 'indiegala', false);
        }
        return out('working', 'Checking IndieGala library status...', 'indiegala', false);
      }

      if (st.indieGalaState === 'none') {
        var csrfEl = document.querySelector('input[name="csrfmiddlewaretoken"]');
        var csrfToken = csrfEl ? csrfEl.getAttribute('value') : null;
        var pidMatch = document.documentElement.outerHTML.match(/\\/imgs\\/devs\\/freebies\\/products\\/([0-9a-f-]{36})\\//i);
        var slug = window.location.pathname.replace(/^\\/+|\\/+\\\$/g, '');
        if (csrfToken && pidMatch && pidMatch[1] && slug) {
          st.indieGalaState = 'pending';
          var ajaxUrl = 'https://freebies.indiegala.com/developers/ajax/add-to-library/' + pidMatch[1] + '/' + slug + '/freebies';
          fetch(ajaxUrl, {
            method: 'POST',
            credentials: 'include',
            headers: {
              'Content-Type': 'application/json',
              'X-CSRFToken': csrfToken,
              'X-CSRF-Token': csrfToken,
              'X-Requested-With': 'XMLHttpRequest'
            }
          }).then(function(r) { return r.json(); }).then(function(data) {
            var s = (data && data.status ? String(data.status) : '').toLowerCase();
            if (s === 'ok') st.indieGalaState = 'claimed';
            else if (s === 'added') st.indieGalaState = 'already';
            else if (s === 'login') st.indieGalaState = 'login';
            else st.indieGalaState = 'failed';
          }).catch(function() { st.indieGalaState = 'failed'; });
          return out('working', 'Claiming IndieGala freebie...', 'indiegala', true);
        }
      }

      if (st.tick > 18) {
        return out('skipped', 'IndieGala Add to Library button unavailable', 'indiegala', false);
      }
      return out('working', 'Processing IndieGala freebie...', 'indiegala', false);
    }

    // -----------------------------------------------------------------------
    // 6. PRIME GAMING / AMAZON LUNA (luna.amazon.com / gaming.amazon.com / amazon.in)
    // -----------------------------------------------------------------------
    if (host.indexOf('luna.amazon.') !== -1 ||
        host.indexOf('gaming.amazon.') !== -1 ||
        host.indexOf('amazon.') !== -1) {
      if (hrefLower.indexOf('/ap/signin') !== -1 ||
          hrefLower.indexOf('/signin') !== -1 ||
          hrefLower.indexOf('/login') !== -1 ||
          document.querySelector('input[name="email"], input[name="password"], #ap_email, #ap_password')) {
        return out('needs_login', 'Sign in with Amazon — auto-claim resumes automatically', 'prime', false);
      }

      var primeTxt = renderedTextLower(document);
      if (primeTxt.indexOf('already collected') !== -1 ||
          primeTxt.indexOf('item collected') !== -1 ||
          primeTxt.indexOf('successfully claimed') !== -1 ||
          (primeTxt.indexOf('collected') !== -1 &&
              (primeTxt.indexOf('how to redeem') !== -1 ||
               primeTxt.indexOf('claim code') !== -1 ||
               primeTxt.indexOf('redeem your code') !== -1 ||
               primeTxt.indexOf('download') !== -1))) {
        return out('claimed', 'Collected on Prime Gaming / Amazon Luna ✓', 'prime', false);
      }

      var primeBtns = document.querySelectorAll(
        'button, a[role="button"], [data-a-target*="claim"], [data-testid*="claim"]'
      );
      var hasTryPrime = false;
      var hasSignInCta = false;
      for (var pi = 0; pi < primeBtns.length; pi++) {
        var pb = primeBtns[pi];
        if (!isVisibleEl(pb) || pb.disabled) continue;
        var pt = norm(pb.textContent).toLowerCase();
        if (pt === 'claim game' ||
            pt === 'get game' ||
            pt === 'claim now' ||
            pt === 'complete claim' ||
            pt === 'claim') {
          if (!st.primeClickedClaim) {
            st.primeClickedClaim = true;
            realClick(pb);
            return out('working', 'Claiming on Prime Gaming / Luna...', 'prime', true);
          }
          return out('working', 'Confirming Prime Gaming collection...', 'prime', false);
        }
        if (pt.indexOf('try prime') !== -1 ||
            pt.indexOf('activate prime') !== -1 ||
            pt.indexOf('join prime') !== -1) {
          hasTryPrime = true;
        }
        if (pt === 'sign in' || pt === 'log in') {
          hasSignInCta = true;
        }
      }

      if (hasSignInCta) {
        return out('needs_login', 'Tap Sign in on Luna / Prime — auto-claim resumes', 'prime', false);
      }
      if (hasTryPrime) {
        return out('skipped', 'Active Amazon Prime membership required to claim', 'prime', false);
      }
      if (st.tick > 12) {
        return out('needs_user', 'Tap Claim Game below — Aureon detects collection', 'prime', false);
      }
      return out('working', 'Loading Prime Gaming / Luna offer...', 'prime', false);
    }

    // -----------------------------------------------------------------------
    // 7. GENERIC FALLBACK (Free giveaway portals)
    // -----------------------------------------------------------------------
    if (hrefLower.indexOf('/login') !== -1 ||
        hrefLower.indexOf('/signin') !== -1 ||
        hrefLower.indexOf('ap/signin') !== -1) {
      return out('needs_login', 'Sign in below — auto-claim resumes automatically', HINT_STORE, false);
    }

    var bodyGeneric = renderedTextLower(document);
    if (hrefLower.indexOf('/thankyou') !== -1 ||
        hrefLower.indexOf('order-complete') !== -1 ||
        bodyGeneric.indexOf('already in your library') !== -1 ||
        bodyGeneric.indexOf('added to your library') !== -1 ||
        bodyGeneric.indexOf('you own this game') !== -1 ||
        bodyGeneric.indexOf('thanks for your order') !== -1 ||
        bodyGeneric.indexOf('thank you for your order') !== -1) {
      return out('claimed', 'Confirmed claimed in your account ✓', HINT_STORE, false);
    }

    if (!st.genericClicked) {
      var btnsGen = document.querySelectorAll('button, a.button, [role="button"]');
      for (var gi = 0; gi < btnsGen.length; gi++) {
        var gb = btnsGen[gi];
        if (!isVisibleEl(gb) || gb.disabled) continue;
        var gTxtBtn = norm(gb.textContent).toLowerCase();
        if (gTxtBtn === 'get the game' ||
            gTxtBtn === 'get it now' ||
            gTxtBtn === 'claim game' ||
            gTxtBtn === 'claim' ||
            gTxtBtn === 'get free game') {
          st.genericClicked = true;
          realClick(gb);
          return out('working', 'Clicking free claim button...', HINT_STORE, true);
        }
      }
    }

    if (st.tick > 12) {
      return out('needs_user', 'Tap claim button below if prompted — Aureon detects receipt', HINT_STORE, false);
    }

    return out('working', 'Loading store claim page...', HINT_STORE, false);
  } catch (e) {
    return JSON.stringify({
      status: 'working',
      step: 'Inspecting page...',
      storeDetected: 'unknown',
      didAction: false
    });
  }
})();
''';
  }
}
