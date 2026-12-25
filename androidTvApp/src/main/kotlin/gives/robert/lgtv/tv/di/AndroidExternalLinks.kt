package gives.robert.lgtv.tv.di

import android.app.Application
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.navigation.ExternalLinks
import androidx.core.net.toUri

/** [ExternalLinks] with an Android "view this link" intent: the box picks the app (YouTube for its links). */
@ContributesBinding(AppScope::class)
@Inject
class AndroidExternalLinks(private val application: Application) : ExternalLinks {
    override fun open(url: String): Boolean {
        val intent = Intent(Intent.ACTION_VIEW, url.toUri()).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            application.startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            // An app that claims the link but doesn't let us start it.
            false
        }
    }
}
