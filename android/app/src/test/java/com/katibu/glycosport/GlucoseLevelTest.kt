package com.katibu.glycosport

import com.katibu.glycosport.core.GlucoseLevel
import org.junit.Assert.assertEquals
import org.junit.Test

class GlucoseLevelTest {
    @Test fun colourBandsFollowTheTargetRangeAnd250() {
        assertEquals(GlucoseLevel.CRITICAL, GlucoseLevel.of(69, 70, 180))
        assertEquals(GlucoseLevel.IN_RANGE, GlucoseLevel.of(70, 70, 180))
        assertEquals(GlucoseLevel.IN_RANGE, GlucoseLevel.of(180, 70, 180))
        assertEquals(GlucoseLevel.HIGH, GlucoseLevel.of(181, 70, 180))
        assertEquals(GlucoseLevel.HIGH, GlucoseLevel.of(250, 70, 180))
        assertEquals(GlucoseLevel.CRITICAL, GlucoseLevel.of(251, 70, 180))
    }
}
