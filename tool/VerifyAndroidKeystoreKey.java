import java.io.File;
import java.security.Key;
import java.security.KeyStore;

public final class VerifyAndroidKeystoreKey {
    private VerifyAndroidKeystoreKey() {}

    public static void main(String[] arguments) throws Exception {
        if (arguments.length != 1) {
            throw new IllegalArgumentException(
                "Usage: <keystore>"
            );
        }

        KeyStore keyStore = KeyStore.getInstance(
            new File(arguments[0]),
            requiredEnvironment("ANDROID_KEYSTORE_PASSWORD").toCharArray()
        );
        Key key = keyStore.getKey(
            requiredEnvironment("ANDROID_KEY_ALIAS"),
            requiredEnvironment("ANDROID_KEY_PASSWORD").toCharArray()
        );

        if (key == null) {
            throw new IllegalStateException("Private key not found for configured alias.");
        }
    }

    private static String requiredEnvironment(String name) {
        String value = System.getenv(name);
        if (value == null || value.isBlank()) {
            throw new IllegalStateException("Missing required environment variable: " + name);
        }
        return value;
    }
}
