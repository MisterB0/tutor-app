package com.misterb0.tutor

import android.content.Context
import java.io.File

/**
 * Where downloaded models live.
 *
 * Models are multi-gigabyte, so they are kept in `noBackupFilesDir`. Android's
 * Auto Backup has a small size limit; keeping the models out of it stops them
 * from blocking the backup of the (small) learning database.
 */
object ModelStorage {
    @Synchronized
    fun dir(context: Context): File {
        val target = File(context.noBackupFilesDir, "models").apply { mkdirs() }
        val legacy = File(context.filesDir, "models")
        if (legacy.isDirectory) {
            legacy.listFiles()?.forEach { file ->
                val destination = File(target, file.name)
                if (!file.isFile || destination.exists()) return@forEach
                // Same partition, so this is normally an instant rename.
                if (!file.renameTo(destination)) {
                    runCatching {
                        val temporary = File(target, file.name + ".migrating")
                        file.copyTo(temporary, overwrite = true)
                        if (temporary.renameTo(destination)) file.delete() else temporary.delete()
                    }
                }
            }
            if (legacy.listFiles().isNullOrEmpty()) legacy.delete()
        }
        // Models the app no longer offers would fill the storage with no way to delete them.
        listOf(target, context.cacheDir).flatMap { it.listFiles().orEmpty().toList() }
            .filter { it.isFile && (it.name.startsWith("LFM") || it.name.startsWith("Qwen")) }
            .forEach { it.delete() }
        return target
    }
}
