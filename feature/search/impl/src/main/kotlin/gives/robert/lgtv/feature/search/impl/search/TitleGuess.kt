package gives.robert.lgtv.feature.search.impl.search

// Turning what someone said ("the one where Matt Damon grows potatoes on Mars") into a title the
// server's search finds: the on-device model names it, and the answer is read back here.

/** "The Martian (2015)", with any "Title:", quotes or ** around it. */
private val TITLE_AND_YEAR = Regex("""^(.+?)\s*\((\d{4})\)""")
private val LABEL = Regex("""^(title|movie|show|answer)\s*:\s*""", RegexOption.IGNORE_CASE)
/** "1. ", "2) ", "- " in front of a list line. */
private val LIST_NUMBER = Regex("""^(\d+[.)]|[-•*])\s+""")
private const val DECORATION = "*\"'`“”‘’ "
/** Markdown bold, underline and code marks (a single * can be part of a title: M*A*S*H). */
private val EMPHASIS = Regex("""\*\*|__|`""")
/** A single * opening or closing the line (italics). */
private val ITALICS = Regex("""^\*(?=\S)|(?<=\S)\*$""")
/** How a model talks before (or instead of) its list. */
private val CHATTER_OPENING = Regex("""^(sure[,!.]|okay[,!.]|here (is|are)\b|here's (a|an|some|my|the)\b|i think[,:]?\s+(it|this|that|these|the)\b)""", RegexOption.IGNORE_CASE)
private val YEAR = Regex("""\(\d{4}\)""")
/** A sentence with more words than this and no year is talk, not a title. */
private const val LONGEST_UNDATED_SENTENCE = 6

/** The model's answer: the [title] to search for, and its [year] when it gave one. */
data class TitleGuess(val title: String, val year: Int?) {
    override fun toString(): String = if (year != null) "$title ($year)" else title
}

/** At most this many guesses are searched. */
const val MAX_GUESSES = 5

/**
 * The instruction for the model: its [MAX_GUESSES] likeliest movies or shows for [info], one per
 * line as name and year. A worked example first: tried on the real model, a 1B model only told the
 * format repeated the description back as a "title"; one guess alone was often wrong.
 */
fun titlePrompt(info: String): String =
    "Name the $MAX_GUESSES movies or TV shows that best match the description, most likely first, the " +
        "way Jellyfin and Plex can find them in a search. One per line, as: Title (Year)\n\n" +
        "Description: a hacker learns reality is a simulation run by machines\nAnswer:\n" +
        "The Matrix (1999)\nThe Thirteenth Floor (1999)\nDark City (1998)\neXistenZ (1999)\nInception (2010)\n\n" +
        "Description: ${info.trim()}\nAnswer:\n"

/** Each line of the model's [answer] that names a title, in its order, once each, at most [MAX_GUESSES]. */
fun parseTitleGuesses(answer: String): List<TitleGuess> =
    answer.lineSequence()
        .mapNotNull(::parseTitleGuess)
        .distinctBy { guess -> guess.title.lowercase() }
        .take(MAX_GUESSES)
        .toList()

/** The title (and year) in one line of the model's answer ("1. **Con Air (1997)**"); null when there's none. */
fun parseTitleGuess(line: String): TitleGuess? {
    val unmarked = line.trim().replace(EMPHASIS, "").trim().replace(ITALICS, "")
    val trimmed = unmarked.replace(LIST_NUMBER, "")
    if (trimmed.isEmpty()) return null
    val cleaned = trimmed.trim { character -> character in DECORATION }.replace(LABEL, "").trim { character -> character in DECORATION }
    // "Here are 5 movies:" introduces the list; it isn't a title.
    if (cleaned.endsWith(":") || isChatter(cleaned)) return null
    val match = TITLE_AND_YEAR.find(cleaned)
    val title = (match?.groupValues?.get(1) ?: cleaned).trim { character -> character in DECORATION }
    if (title.isEmpty()) return null
    return TitleGuess(title, match?.groupValues?.get(2)?.toInt())
}

/** "Sure, here are some guesses.": talk around the list. A line with a year is a title. */
private fun isChatter(line: String): Boolean {
    if (YEAR.containsMatchIn(line)) return false
    return CHATTER_OPENING.containsMatchIn(line) || (line.endsWith(".") && line.split(' ').size > LONGEST_UNDATED_SENTENCE)
}
