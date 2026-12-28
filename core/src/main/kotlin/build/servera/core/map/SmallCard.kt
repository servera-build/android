package build.servera.core.map

import kotlin.math.max
import kotlin.math.round

/** A service's card on a project seen from afar, and the room its name has there. */
class SmallCard(val box: Box, volume: Boolean) {
    /** The part above the volume, where the map has the name; type and mark shrink with the card. */
    val face: Float = if (volume) round(box.height * MapLayout.CARD_HEIGHT / MapLayout.WITH_VOLUME) else box.height
    /** The size of a mark beside a name. */
    private val beside = minOf(16f, max(12f, box.width * 0.15f), face * 0.68f)
    /** The size of the mark, with the name written that large, or alone. */
    fun mark(size: Float?): Float = if (size == null) minOf(20f, box.width * 0.6f, face * 0.68f) else beside
    private fun fits(size: Float, name: Float) = box.width >= beside + size / 2 + name + 10

    companion object {
        /** The largest and the smallest a name is written. */
        private val sizes = listOf(11f, 9.5f)

        /**
         * How large the names on a map are written; null is the marks alone. Every card has its name, or none has: one
         * name among many marks would look like the one that matters. `width`: how wide the name of the n-th card is then.
         */
        fun size(cards: List<SmallCard>, width: (Int, Float) -> Float): Float? = sizes.firstOrNull { size -> cards.withIndex().all { (i, card) -> card.fits(size, width(i, size)) } }
    }
}
