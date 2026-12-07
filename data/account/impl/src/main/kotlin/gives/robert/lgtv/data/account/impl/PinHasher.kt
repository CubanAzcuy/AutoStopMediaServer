package gives.robert.lgtv.data.account.impl

import java.security.MessageDigest
import java.security.SecureRandom
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec

/**
 * PINs as salted PBKDF2 hashes, so the database never holds one as typed. (Four digits are few:
 * this keeps them out of sight, it can't make them strong.)
 */
internal object PinHasher {
    private const val ITERATIONS = 20_000
    private const val KEY_BITS = 256
    private const val SALT_BYTES = 16
    private val random = SecureRandom()

    /** A PIN is exactly 4 digits. */
    fun requireValid(pin: String) = require(pin.length == 4 && pin.all { it in '0'..'9' }) { "a PIN is 4 digits" }

    fun newSalt(): String = ByteArray(SALT_BYTES).also(random::nextBytes).toHex()

    fun hash(pin: String, salt: String): String {
        val spec = PBEKeySpec(pin.toCharArray(), salt.hexToBytes(), ITERATIONS, KEY_BITS)
        return SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded.toHex()
    }

    /** Compares in constant time. */
    fun matches(pin: String, salt: String, expectedHash: String): Boolean =
        MessageDigest.isEqual(hash(pin, salt).hexToBytes(), expectedHash.hexToBytes())

    private fun ByteArray.toHex(): String = joinToString("") { byte -> "%02x".format(byte) }

    private fun String.hexToBytes(): ByteArray = chunked(2).map { pair -> pair.toInt(16).toByte() }.toByteArray()
}
