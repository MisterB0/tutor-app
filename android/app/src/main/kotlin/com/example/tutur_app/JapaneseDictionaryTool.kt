package com.example.tutur_app

import android.database.sqlite.SQLiteDatabase
import com.google.ai.edge.litertlm.Tool
import com.google.ai.edge.litertlm.ToolParam
import com.google.ai.edge.litertlm.ToolSet

/** Small offline starter lexicon used by the local tutor. It can later be
 * replaced with a licensed, complete Japanese dictionary dataset. */
class JapaneseDictionaryTool(private val databasePath: String? = null) : ToolSet {
    private data class Entry(val japanese: String, val reading: String, val meaning: String)

    private val entries = listOf(
        Entry("こんにちは", "こんにちは", "hello; good afternoon"),
        Entry("ありがとう", "ありがとう", "thank you"),
        Entry("すみません", "すみません", "excuse me; I am sorry"),
        Entry("はい", "はい", "yes"),
        Entry("いいえ", "いいえ", "no"),
        Entry("水", "みず", "water"),
        Entry("食べる", "たべる", "to eat"),
        Entry("飲む", "のむ", "to drink"),
        Entry("行く", "いく", "to go"),
        Entry("見る", "みる", "to see; to watch"),
        Entry("猫", "ねこ", "cat"),
        Entry("犬", "いぬ", "dog"),
        Entry("本", "ほん", "book"),
        Entry("学生", "がくせい", "student"),
        Entry("先生", "せんせい", "teacher"),
        Entry("友達", "ともだち", "friend"),
        Entry("日本", "にほん", "Japan"),
        Entry("日本語", "にほんご", "Japanese language"),
        Entry("今日", "きょう", "today"),
        Entry("明日", "あした", "tomorrow"),
        Entry("大きい", "おおきい", "big; large"),
        Entry("小さい", "ちいさい", "small"),
        Entry("おいしい", "おいしい", "delicious"),
        Entry("かわいい", "かわいい", "cute"),
        Entry("勉強", "べんきょう", "study; learning"),
        Entry("学ぶ", "まなぶ", "to learn"),
        Entry("話す", "はなす", "to speak"),
        Entry("聞く", "きく", "to listen; to ask"),
        Entry("読む", "よむ", "to read"),
        Entry("書く", "かく", "to write"),
    )

    @Tool(description = "Search the built-in offline Japanese-English starter dictionary. Search by Japanese spelling, kana reading, or English meaning. Return exact matching entries and say when no entry matches.")
    fun searchJapaneseDictionary(
        @ToolParam(description = "The word or short phrase the learner wants to look up") query: String,
    ): List<Map<String, String>> {
        val needle = query.trim().lowercase()
        if (needle.isEmpty()) return emptyList()
        val localMatches = searchInstalledJmDict(needle)
        if (localMatches.isNotEmpty()) return localMatches
        return entries.filter {
            it.japanese.contains(query.trim()) || it.reading.contains(query.trim()) || it.meaning.lowercase().contains(needle)
        }.take(8).map {
            mapOf("japanese" to it.japanese, "reading" to it.reading, "meaning" to it.meaning)
        }
    }

    private fun searchInstalledJmDict(needle: String): List<Map<String, String>> {
        val path = databasePath ?: return emptyList()
        if (!java.io.File(path).isFile) return emptyList()
        return runCatching {
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READONLY).use { database ->
                database.rawQuery(
                    """SELECT e.kanji_json, e.readings_json, e.senses_json
                       FROM dictionary_terms t JOIN dictionary_entries e ON e.id = t.entry_id
                       WHERE t.term >= ? AND t.term < ?
                       GROUP BY e.id
                       ORDER BY CASE WHEN t.term = ? THEN 0 ELSE 1 END
                       LIMIT 8""",
                    arrayOf(needle, prefixEnd(needle), needle),
                ).use { cursor ->
                    buildList {
                        while (cursor.moveToNext()) {
                            val kanji = org.json.JSONArray(cursor.getString(0)).toJoinedString()
                            val readings = org.json.JSONArray(cursor.getString(1)).toJoinedString()
                            val senses = org.json.JSONArray(cursor.getString(2)).flattenStrings().take(18).joinToString("; ")
                            add(
                                mapOf(
                                    "japanese" to listOf(kanji, readings).filter { it.isNotBlank() }.joinToString(" · "),
                                    "reading" to readings,
                                    "meaning" to senses,
                                ),
                            )
                        }
                    }
                }
            }
        }.getOrElse { error ->
            // Do not hide lookup problems (for example a locked database during an import).
            android.util.Log.w("Tutor", "Dictionary lookup failed", error)
            emptyList()
        }
    }

    /** Smallest string greater than every string that starts with [prefix]. */
    private fun prefixEnd(prefix: String): String {
        val last = prefix.codePointBefore(prefix.length)
        var next = last + 1
        if (next in 0xD800..0xDFFF) next = 0xE000
        return prefix.substring(0, prefix.length - Character.charCount(last)) + String(Character.toChars(next))
    }

    private fun org.json.JSONArray.toJoinedString(): String =
        (0 until length()).mapNotNull { optString(it).takeIf(String::isNotBlank) }.joinToString("、")

    private fun org.json.JSONArray.flattenStrings(): List<String> = buildList {
        for (i in 0 until length()) {
            val value = opt(i)
            if (value is org.json.JSONArray) addAll(value.toJoinedString().split("、").filter(String::isNotBlank))
            else if (value is String && value.isNotBlank()) add(value)
        }
    }
}
