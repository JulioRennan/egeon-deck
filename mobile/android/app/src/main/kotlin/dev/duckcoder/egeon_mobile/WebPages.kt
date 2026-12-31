package dev.duckcoder.egeon_mobile

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.net.http.SslError
import android.view.View
import android.view.ViewGroup
import android.webkit.HttpAuthHandler
import android.webkit.SslErrorHandler
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.ProxyConfig
import androidx.webkit.ProxyController
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.json.JSONException
import org.json.JSONObject

/**
 * A página web da prévia (decisão 153): uma `WebView` por página, comandada pelo
 * canal `egeon/web` e mostrada como `egeon/web-view`, como no computador. O que é
 * `localhost` sai pelo proxy do app, até o computador pareado.
 */
class WebPages(private val activity: Activity, engine: FlutterEngine) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE), MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "egeon/web")
    private val pages = mutableMapOf<Int, WebPage>()
    private var nextId = 1

    init {
        channel.setMethodCallHandler(this)
        engine.platformViewsController.registry.registerViewFactory("egeon/web-view", this)
    }

    /** Ir à conversa e voltar encontra a página onde estava: a vista sobrevive à tela. */
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val view = pages[(args as Map<*, *>)["id"]]?.view ?: View(context)
        (view.parent as? ViewGroup)?.removeView(view)
        return object : PlatformView {
            override fun getView() = view
            override fun dispose() {}
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "reachesComputer") return result.success(reaches)
        if (call.method == "create") {
            val id = nextId++
            pages[id] = WebPage(id, activity) { method, said -> channel.invokeMethod(method, said) }
            return useProxy(call) { result.success(id) }
        }
        val id = call.argument<Int>("id")
        val page = pages[id] ?: return result.error("no-page", "página desconhecida", null)
        when (call.method) {
            "load" -> page.load(call.argument<String>("url")!!)
            "goBack" -> page.view.goBack()
            "goForward" -> page.view.goForward()
            "reload" -> page.view.reload()
            "inspect" -> page.inspect(call.argument<String>("script")!!)
            "evaluate" -> page.view.evaluateJavascript(call.argument<String>("script")!!, null)
            "proxy" -> return useProxy(call) { result.success(null) }
            "dispose" -> {
                pages.remove(id)
                page.dispose()
            }
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    private val reaches =
        WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE) &&
            WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE_REVERSE_BYPASS)

    /** O proxy é um só para todas as páginas do app. */
    private fun useProxy(call: MethodCall, done: () -> Unit) {
        val port = call.argument<Int>("port")
        if (port == null || !reaches) return done()
        password = call.argument<String>("password")!!
        val config = ProxyConfig.Builder()
            .addProxyRule("http://127.0.0.1:$port")
            // A lista é lida de trás para frente: por último, esta regra
            // venceria as de baixo, e o localhost iria direto.
            .removeImplicitRules()
            .addBypassRule("localhost")
            .addBypassRule("*.localhost")
            .addBypassRule("127.0.0.1")
            .setReverseBypassEnabled(true)
            .build()
        ProxyController.getInstance()
            .setProxyOverride(config, { it.run() }) { activity.runOnUiThread(done) }
    }

    companion object {
        var password = ""
    }
}

@SuppressLint("SetJavaScriptEnabled")
class WebPage(
    private val id: Int,
    activity: Activity,
    private val say: (String, Map<String, Any?>) -> Unit,
) {
    val view = WebView(activity)

    /** A página à vista é do computador: só então o proxy a atende. */
    private var local = false
    private var loading = false

    /** O endereço que não abriu: o da vista volta a ser o de antes. */
    private var failed: String? = null

    init {
        view.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            useWideViewPort = true
            loadWithOverviewMode = true
            builtInZoomControls = true
            displayZoomControls = false
            mediaPlaybackRequiresUserGesture = false
        }
        // Sem ele, `alert` e `confirm` não aparecem e a página segue como se não.
        view.webChromeClient = WebChromeClient()
        view.webViewClient = Client()
    }

    fun load(url: String) {
        local = isLocal(Uri.parse(url))
        failed = null
        view.loadUrl(url)
    }

    fun inspect(script: String) {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) return
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) return
        WebViewCompat.addWebMessageListener(view, "egeonHost", setOf("*")) { _, message, _, main, _ ->
            val said = message.data?.let(::plain)
            if (main && said != null) say("message", mapOf("id" to id, "message" to said))
        }
        WebViewCompat.addDocumentStartJavaScript(view, script, setOf("*"))
    }

    fun dispose() {
        (view.parent as? ViewGroup)?.removeView(view)
        view.stopLoading()
        view.destroy()
    }

    private fun tell() = say(
        "state",
        mapOf(
            "id" to id,
            "url" to (failed ?: view.url ?: ""),
            "canGoBack" to view.canGoBack(),
            "canGoForward" to view.canGoForward(),
            "loading" to loading,
            "failed" to (failed != null),
        ),
    )

    /** De uma página do computador para fora dele, ou o contrário, quem decide é o app. */
    private fun crosses(url: Uri): Boolean {
        if (url.scheme != "http" && url.scheme != "https" || isLocal(url) == local) return false
        say("crossing", mapOf("id" to id, "url" to url.toString()))
        return true
    }

    private inner class Client : WebViewClient() {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) =
            request.isForMainFrame && crosses(request.url)

        override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
            // O voltar não passa por `shouldOverrideUrlLoading`.
            if (crosses(Uri.parse(url))) return view.stopLoading()
            loading = true
            failed = null
            tell()
        }

        override fun onPageFinished(view: WebView, url: String) {
            loading = false
            tell()
        }

        override fun doUpdateVisitedHistory(view: WebView, url: String, isReload: Boolean) = tell()

        override fun onReceivedError(
            view: WebView,
            request: WebResourceRequest,
            error: WebResourceError,
        ) {
            if (!request.isForMainFrame) return
            failed = request.url.toString()
            loading = false
            tell()
        }

        override fun onReceivedHttpAuthRequest(
            view: WebView,
            handler: HttpAuthHandler,
            host: String,
            realm: String,
        ) {
            // A senha só vai ao proxy: um site pode pedir com o mesmo nome.
            if (realm == "egeon" && host == "127.0.0.1" && local) {
                handler.proceed("egeon", WebPages.password)
            } else {
                handler.cancel()
            }
        }

        /**
         * O `localhost` vai cifrado até o computador, e o certificado dele é o que o
         * servidor de desenvolvimento inventou: não há autoridade para conferir.
         */
        @SuppressLint("WebViewClientOnReceivedSslError")
        override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) =
            if (isLocal(Uri.parse(error.url))) handler.proceed() else handler.cancel()
    }

    private companion object {
        fun isLocal(url: Uri): Boolean {
            val host = url.host?.lowercase() ?: return false
            return host == "localhost" || host.endsWith(".localhost") || host == "127.0.0.1"
        }

        /** Qualquer script da página pode mandar qualquer coisa por aqui. */
        fun plain(text: String): Map<String, Any?>? = try {
            val json = JSONObject(text)
            json.keys().asSequence()
                .associateWith { key -> json.get(key).takeIf { it is String || it is Number } }
        } catch (_: JSONException) {
            null
        }
    }
}
