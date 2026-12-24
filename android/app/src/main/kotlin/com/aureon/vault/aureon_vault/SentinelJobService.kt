package com.aureon.vault.aureon_vault

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Build
import java.util.concurrent.Executors

class SentinelJobService : JobService() {

    companion object {
        const val JOB_ID = 9001

        fun schedule(context: Context, intervalMinutes: Int) {
            val js = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler ?: return
            val clampedMinutes = intervalMinutes.coerceIn(15, 1440)
            val intervalMs = clampedMinutes * 60L * 1000L
            val component = ComponentName(context, SentinelJobService::class.java)
            val builder = JobInfo.Builder(JOB_ID, component)
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPersisted(true)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                builder.setPeriodic(intervalMs, maxOf(JobInfo.getMinFlexMillis(), intervalMs / 4))
            } else {
                builder.setPeriodic(intervalMs)
            }

            js.cancel(JOB_ID)
            js.schedule(builder.build())
        }

        fun cancel(context: Context) {
            val js = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler ?: return
            js.cancel(JOB_ID)
        }

        fun isScheduled(context: Context): Boolean {
            val js = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler ?: return false
            return js.allPendingJobs.any { it.id == JOB_ID }
        }
    }

    override fun onStartJob(params: JobParameters?): Boolean {
        val prefs = getSharedPreferences(AureonSentinelService.PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean("sentinelEnabled", true)) {
            return false
        }
        Executors.newSingleThreadExecutor().execute {
            try {
                AureonSentinelService.performScanCycle(applicationContext, updateOngoingStatus = false)
            } finally {
                jobFinished(params, false)
            }
        }
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = true
}
