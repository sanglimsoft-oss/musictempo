package app.musictempo

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Decodes an audio file to a 16-bit PCM WAV file with at most two channels. */
object WavDecoder {
    fun decode(source: String, target: String) {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(source)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)!!.startsWith("audio/")
            } ?: throw IllegalArgumentException("no audio track")
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            val mime = format.getString(MediaFormat.KEY_MIME)!!
            var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)

            RandomAccessFile(target, "rw").use { out ->
                out.setLength(0)
                out.write(ByteArray(44))
                if (mime == "audio/raw") {
                    // PCM WAV files need no codec.
                    val float = isFloat(format)
                    val buffer = ByteBuffer.allocate(1 shl 20)
                    while (true) {
                        val size = extractor.readSampleData(buffer, 0)
                        if (size < 0) break
                        buffer.position(0).limit(size)
                        write(out, buffer, channels, float)
                        buffer.clear()
                        extractor.advance()
                    }
                } else {
                    val decoder = MediaCodec.createDecoderByType(mime)
                    codec = decoder
                    decoder.configure(format, null, null, 0)
                    decoder.start()
                    val info = MediaCodec.BufferInfo()
                    var float = false
                    var inputDone = false
                    var idle = 0
                    while (true) {
                        if (!inputDone) {
                            val index = decoder.dequeueInputBuffer(10_000)
                            if (index >= 0) {
                                val size = extractor.readSampleData(decoder.getInputBuffer(index)!!, 0)
                                if (size < 0) {
                                    decoder.queueInputBuffer(
                                        index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                                    )
                                    inputDone = true
                                } else {
                                    decoder.queueInputBuffer(index, 0, size, extractor.sampleTime, 0)
                                    extractor.advance()
                                }
                            }
                        }
                        val index = decoder.dequeueOutputBuffer(info, 10_000)
                        if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                            val changed = decoder.outputFormat
                            rate = changed.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                            channels = changed.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                            float = isFloat(changed)
                        } else if (index >= 0) {
                            idle = 0
                            val buffer = decoder.getOutputBuffer(index)!!
                            buffer.position(info.offset).limit(info.offset + info.size)
                            write(out, buffer, channels, float)
                            decoder.releaseOutputBuffer(index, false)
                            if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                        } else if (inputDone && ++idle > 500) {
                            throw IllegalStateException("decoder stalled")
                        }
                    }
                }
                writeHeader(out, rate, minOf(channels, 2))
            }
        } finally {
            codec?.release()
            extractor.release()
        }
    }

    private fun isFloat(format: MediaFormat) =
        format.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
            format.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT

    private fun write(out: RandomAccessFile, input: ByteBuffer, channels: Int, float: Boolean) {
        val data = input.slice().order(ByteOrder.nativeOrder())
        val width = if (float) 4 else 2
        val frames = data.remaining() / (width * channels)
        val kept = minOf(channels, 2)
        val pcm = ByteBuffer.allocate(frames * kept * 2).order(ByteOrder.LITTLE_ENDIAN)
        for (frame in 0 until frames) {
            for (channel in 0 until kept) {
                val at = (frame * channels + channel) * width
                if (float) {
                    val value = (data.getFloat(at) * 32768f).coerceIn(-32768f, 32767f)
                    pcm.putShort(value.toInt().toShort())
                } else {
                    pcm.putShort(data.getShort(at))
                }
            }
        }
        out.write(pcm.array())
    }

    private fun writeHeader(out: RandomAccessFile, rate: Int, channels: Int) {
        val size = (out.length() - 44).toInt()
        if (size <= 0) throw IllegalStateException("no audio decoded")
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        header.put("RIFF".toByteArray()).putInt(36 + size).put("WAVE".toByteArray())
        header.put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(channels.toShort())
        header.putInt(rate).putInt(rate * channels * 2)
        header.putShort((channels * 2).toShort()).putShort(16)
        header.put("data".toByteArray()).putInt(size)
        out.seek(0)
        out.write(header.array())
    }
}
