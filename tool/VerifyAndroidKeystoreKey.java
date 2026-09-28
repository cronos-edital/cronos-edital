import java.io.File;
import java.security.Key;
import java.security.KeyStore;

public final class VerifyAndroidKeystoreKey {
    private VerifyAndroidKeystoreKey() {}

    public static void main(String[] arguments) throws Exception {
        if (arguments.length != 4) {
            throw new IllegalArgumentException(
                "Usage: <keystore> <store-password> <alias> <key-password>"
            );
        }

        KeyStore keyStore = KeyStore.getInstance(
            new File(arguments[0]),
            arguments[1].toCharArray()
        );
        Key key = keyStore.getKey(arguments[2], arguments[3].toCharArray());

        if (key == null) {
            throw new IllegalStateException("Private key not found for configured alias.");
        }
    }
}
