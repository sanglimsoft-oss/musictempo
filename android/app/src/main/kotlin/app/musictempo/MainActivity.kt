package app.musictempo

import android.os.Handler
import android.os.Looper
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
    private val executor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.musictempo/decoder")
            .setMethodCallHandler { call, result ->
                val source = call.argument<String>("source")
                val target = call.argument<String>("target")
                if (call.method != "decode" || source == null || target == null) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val main = Handler(Looper.getMainLooper())
                executor.execute {
                    try {
                        WavDecoder.decode(source, target)
                        main.post { result.success(null) }
                    } catch (e: Exception) {
                        main.post { result.error("decode", e.message, null) }
                    }
                }
            }
    }
}
