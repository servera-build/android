package build.servera.app.push

import build.servera.app.BuildConfig
import build.servera.app.model.Store
import com.google.android.gms.tasks.Task
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.installations.FirebaseInstallations
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/** What carries notifications to this phone. Another one than Google's would be put in here (docs/push.md). */
interface PushTransport {
    /** The phone's address at the service, as the relay takes it (the fields of POST /v1/grants). Throws when it gives none. */
    suspend fun address(): Map<String, String>
    /** Nothing is to come any more: the service forgets the phone. */
    suspend fun leave()

    companion object {
        /** Null in a build without a Firebase project: it has no way to be told. */
        val installed: PushTransport? by lazy {
            if (listOf(BuildConfig.FIREBASE_APP, BuildConfig.FIREBASE_PROJECT, BuildConfig.FIREBASE_KEY).any { it.isEmpty() }) null else FirebaseTransport()
        }
    }
}

/** Firebase Cloud Messaging. It is asked for nothing before the person turns notifications on (the manifest turns its own start off). */
private class FirebaseTransport : PushTransport {
    class NoAnswer : Exception("Google’s notification service did not answer. It needs a connection, and Google Play services on this device.")

    init {
        FirebaseApp.initializeApp(
            Store.context,
            FirebaseOptions.Builder().setApplicationId(BuildConfig.FIREBASE_APP).setProjectId(BuildConfig.FIREBASE_PROJECT).setApiKey(BuildConfig.FIREBASE_KEY)
                // The project's number, which an app's id holds: "1:<number>:android:<app>".
                .setGcmSenderId(BuildConfig.FIREBASE_APP.split(":").getOrNull(1)).build(),
        )
    }

    override suspend fun address(): Map<String, String> {
        val id = answer { FirebaseMessaging.getInstance().register().done(); FirebaseInstallations.getInstance().id.done() }
        return address(id ?: throw NoAnswer())
    }

    override suspend fun leave() { answer { FirebaseMessaging.getInstance().unregister().done() } }

    /** Google's own words for what went wrong ("SERVICE_NOT_AVAILABLE") help nobody. */
    private suspend fun <T : Any> answer(ask: suspend () -> T?): T? =
        try { withTimeoutOrNull(30_000) { ask() } } catch (e: CancellationException) { throw e } catch (_: Exception) { null }
}

private fun address(id: String) = mapOf("app" to "android", "fid" to id)

private suspend fun <T> Task<T>.done(): T? = suspendCancellableCoroutine { waits ->
    addOnCompleteListener(Runnable::run) { task ->
        val error = task.exception
        if (error != null) waits.resumeWithException(error) else if (task.isCanceled) waits.cancel() else waits.resume(task.result)
    }
}

/** Where Google hands over what arrives, whether or not the app is open. */
class PushService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) = PushNotices.arrived(message.data)

    /** The phone has an address, or another one than before. Google keeps the app alive only until this returns. */
    override fun onRegistered(installationId: String) = runBlocking { PushRegistry.moved(address(installationId)) }
}
