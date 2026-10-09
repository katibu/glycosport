package com.katibu.glycosport

import com.katibu.glycosport.sessions.StoreFiles
import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.file.Files

/** The store never loses a file it cannot read, and never leaves half a file. */
class StoreFilesTest {
    private val folder: File = Files.createTempDirectory("store").toFile()
    private val parseList = { text: String -> JSONArray(text).length() }

    @Test fun unreadableFileIsMovedAsideAndKept() {
        File(folder, "archives.json").writeText("not json")
        assertEquals(0, StoreFiles.read(folder, "archives.json", 0, parseList))
        StoreFiles.write(folder, "archives.json", "[1]")

        val aside = folder.listFiles()!!.single { it.name.startsWith("archives.json.corrupt-") }
        assertEquals("not json", aside.readText())
        assertEquals("[1]", File(folder, "archives.json").readText())
    }

    @Test fun missingFileIsEmptyAndWriteReplacesTheOldOne() {
        assertEquals(0, StoreFiles.read(folder, "names.json", 0, parseList))
        StoreFiles.write(folder, "names.json", "[1,2]")
        StoreFiles.write(folder, "names.json", "[1,2,3]")
        assertEquals(3, StoreFiles.read(folder, "names.json", 0, parseList))
        assertFalse(File(folder, "names.json.tmp").exists())
        assertTrue(folder.listFiles()!!.none { it.name.contains("corrupt") })
    }
}
