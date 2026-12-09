package com.example.tutur_app

import android.content.ContentValues
import android.database.sqlite.SQLiteDatabase
import com.google.ai.edge.litertlm.Tool
import com.google.ai.edge.litertlm.ToolParam
import com.google.ai.edge.litertlm.ToolSet
import java.io.File

/** LiteRT-LM ToolSet allowing the AI tutor to dynamically read and update
 * the learner's profile (goal, level, grammar focus, recurring mistakes). */
class LearnerProfileTool(private val databasePath: String? = null) : ToolSet {

    @Tool(
        description = "Update or adjust the learner's profile (targetGoal, currentLevel, grammarFocus, recurringMistakes) based on what the user knows, their learning goals, current Japanese proficiency level, grammar topics focused on, or recurring mistakes observed. Omit parameters or pass empty string for fields that should remain unchanged.",
    )
    fun updateLearnerProfile(
        @ToolParam(description = "The learner's target learning goal or purpose (e.g. 'JLPT N4', 'Travel to Tokyo', 'Casual conversation'). Pass empty string if unchanged.") targetGoal: String = "",
        @ToolParam(description = "The learner's current Japanese proficiency level (e.g. 'Beginner', 'JLPT N5', 'Intermediate'). Pass empty string if unchanged.") currentLevel: String = "",
        @ToolParam(description = "Grammar or language topics currently being focused on (e.g. 'Te-form verbs, particles wa/ga'). Pass empty string if unchanged.") grammarFocus: String = "",
        @ToolParam(description = "Recurring mistakes or weak points observed for this learner (e.g. 'Confuses particle ni and de'). Pass empty string if unchanged.") recurringMistakes: String = "",
    ): String {
        val path = databasePath ?: return "Database unavailable to update profile."
        if (!File(path).isFile) return "Database file not found."
        return runCatching {
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READWRITE).use { db ->
                db.enableWriteAheadLogging()
                fun updateKey(key: String, value: String) {
                    val trimmed = value.trim()
                    if (trimmed.isEmpty() ||
                        trimmed.equals("null", ignoreCase = true) ||
                        trimmed.equals("none", ignoreCase = true) ||
                        trimmed.equals("unchanged", ignoreCase = true)
                    ) return
                    val values = ContentValues().apply {
                        put("key", key)
                        put("value", trimmed)
                    }
                    db.insertWithOnConflict("app_settings", null, values, SQLiteDatabase.CONFLICT_REPLACE)
                }

                updateKey("learner_goal", targetGoal)
                updateKey("learner_level", currentLevel)
                updateKey("learner_grammar_focus", grammarFocus)
                updateKey("learner_recurring_mistakes", recurringMistakes)
            }
            "Learner profile updated successfully."
        }.getOrElse { error ->
            android.util.Log.w("Tutor", "Failed to update learner profile", error)
            "Failed to update learner profile: ${error.message}"
        }
    }

    @Tool(description = "Read the learner's current profile details (targetGoal, currentLevel, grammarFocus, recurringMistakes).")
    fun readLearnerProfile(): Map<String, String> {
        val path = databasePath ?: return emptyMap()
        if (!File(path).isFile) return emptyMap()
        return runCatching {
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
                val map = mutableMapOf<String, String>()
                db.rawQuery("SELECT key, value FROM app_settings WHERE key LIKE 'learner_%'", null).use { cursor ->
                    while (cursor.moveToNext()) {
                        val key = cursor.getString(0)
                        val value = cursor.getString(1)
                        if (key != null && value != null) {
                            map[key] = value
                        }
                    }
                }
                map
            }
        }.getOrElse { emptyMap() }
    }
}
