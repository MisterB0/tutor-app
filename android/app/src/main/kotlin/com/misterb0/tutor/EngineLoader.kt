package com.misterb0.tutor

import android.app.ActivityManager
import android.content.Context
import android.util.Log
import com.google.ai.edge.litertlm.Backend
import com.google.ai.edge.litertlm.Engine
import com.google.ai.edge.litertlm.EngineConfig
import com.google.ai.edge.litertlm.ExperimentalApi
import com.google.ai.edge.litertlm.SpeculativeDecodingConfig
import com.google.ai.edge.litertlm.SpeculativeDecodingMode
import java.io.File

/** Picks the fastest setting the device can start: GPU before CPU, with speculative decoding first. */
@OptIn(ExperimentalApi::class)
object EngineLoader {
    /**
     * 8 GB phones report about 7.5 GB. Below this they keep a shorter context,
     * and E4B runs without speculative decoding: Android killed it for memory
     * on a Pixel 8.
     */
    private const val SMALL_PHONE_BYTES = 9L * 1024 * 1024 * 1024

    /** Only the Gemma files have image and audio parts; the others bring their own context size. */
    fun isTextOnly(model: File) = !model.name.startsWith("gemma")

    class Loaded(val engine: Engine, val backend: String, val speculative: Boolean)

    fun create(
        context: Context,
        model: File,
        backend: String,
        speculative: Boolean,
        cacheDir: File,
        vision: Boolean = true,
    ): Engine {
        fun backend() = if (backend == "GPU") Backend.GPU() else Backend.CPU()
        val memory = ActivityManager.MemoryInfo()
        context.getSystemService(ActivityManager::class.java).getMemoryInfo(memory)
        return Engine(
            EngineConfig(
                modelPath = model.absolutePath,
                backend = backend(),
                visionBackend = if (vision && !isTextOnly(model)) backend() else null,
                audioBackend = if (isTextOnly(model)) null else Backend.CPU(),
                maxNumTokens = if (memory.totalMem < SMALL_PHONE_BYTES && !isTextOnly(model)) 4096 else null,
                cacheDir = cacheDir.absolutePath,
                speculativeDecodingConfig = SpeculativeDecodingConfig(
                    if (speculative) SpeculativeDecodingMode.ON else SpeculativeDecodingMode.OFF,
                ),
            ),
        )
    }

    /** Returns an initialized engine, or throws the last error when no setting starts. */
    fun load(context: Context, model: File): Loaded {
        // On the CPU, Google recommends it for E4B only; E2B can get slower when chatting.
        val onCpu = model.name.contains("E4B")
        val memory = ActivityManager.MemoryInfo()
        val activity = context.getSystemService(ActivityManager::class.java)
        activity.getMemoryInfo(memory)
        val tight = model.name.contains("E4B") && memory.totalMem < SMALL_PHONE_BYTES
        val settings = listOfNotNull(
            ("GPU" to true).takeIf { !tight && !isTextOnly(model) },
            "GPU" to false,
            ("CPU" to true).takeIf { onCpu && !tight },
            "CPU" to false,
        )
        var failure: Throwable? = null
        for ((backend, speculative) in settings) {
            var engine: Engine? = null
            try {
                // Without room for its cache the CPU engine kills the app instead of failing.
                if (backend == "CPU" && context.cacheDir.listFiles()?.none { it.name.contains("xnnpack") } != false) {
                    ModelTest.requireCpuSpace(context, model)
                }
                // Logged first: a driver crash here leaves no exception behind.
                CrashLog.add(context, "Starting engine $backend, speculative $speculative, ${model.name}")
                engine = create(context, model, backend, speculative, context.cacheDir)
                engine.initialize()
                Log.i("Tutor", "Engine: $backend, speculative decoding $speculative")
                activity.getMemoryInfo(memory)
                CrashLog.add(context, "Engine started: $backend, ${memory.availMem / (1024 * 1024)} MB RAM free")
                return Loaded(engine, backend, speculative)
            } catch (error: Throwable) {
                Log.w("Tutor", "Engine $backend (speculative $speculative) did not start", error)
                CrashLog.add(context, "Engine $backend did not start: ${error.message}")
                failure = error
                try { engine?.close() } catch (_: Throwable) {}
            }
        }
        throw checkNotNull(failure)
    }
}
