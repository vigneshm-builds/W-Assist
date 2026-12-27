package app.deadlineradar.deadline_radar

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.util.concurrent.TimeUnit

/**
 * Reads the text in a photo, on the phone. The photo itself is not kept. Not to
 * be called on the main thread.
 */
object PhotoReader {
    fun read(context: Context, photo: Uri) = read(InputImage.fromFilePath(context, photo))

    fun read(photo: Bitmap) = read(InputImage.fromBitmap(photo, 0))

    private fun read(image: InputImage): String? =
        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS).use { reader ->
            val found = Tasks.await(reader.process(image), 20, TimeUnit.SECONDS)
            PhotoText.of(found.textBlocks.map { block -> block.lines.map { it.text } })
        }
}
