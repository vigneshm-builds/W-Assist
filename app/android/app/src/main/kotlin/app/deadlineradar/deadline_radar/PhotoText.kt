package app.deadlineradar.deadline_radar

/** Makes sentences again of the lines that were read in a photo. */
object PhotoText {
    private const val MOST = 3000

    /** A line that goes on in the next one ends like this. */
    private val open = Regex("""(?:,|-|\b(?:a|an|the|of|on|by|to|for|from|before|after|till|until|and|or|is|are|be|in|at|with|will|your|our))$""", RegexOption.IGNORE_CASE)
    private val word = Regex("""\p{L}{3,}""")

    /**
     * The text of [blocks], each a list of lines, or null when it says too little
     * to be a notice: a photo of people, a sticker, a logo.
     */
    fun of(blocks: List<List<String>>): String? {
        val text = blocks.map { join(it) }.filter { it.isNotEmpty() }.joinToString("\n").take(MOST)
        return text.takeIf { word.findAll(it).count() >= 4 }
    }

    private fun join(lines: List<String>): String {
        val out = StringBuilder()
        for (line in lines.map { it.trim() }.filter { it.isNotEmpty() }) {
            if (out.isNotEmpty()) {
                val goesOn = line.first().isLowerCase() || open.containsMatchIn(out)
                out.append(if (goesOn) ' ' else '\n')
            }
            out.append(line)
        }
        return out.toString()
    }
}
