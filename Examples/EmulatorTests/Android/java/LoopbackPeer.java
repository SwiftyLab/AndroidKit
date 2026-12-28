package com.soumyamahunt.emulatortests;

import android.util.Log;
import java.io.DataInputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.net.InetAddress;
import java.net.Socket;
import java.nio.file.Files;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.KeyStore;
import java.security.cert.Certificate;
import java.security.cert.CertificateFactory;
import java.security.spec.PKCS8EncodedKeySpec;
import javax.net.ssl.KeyManagerFactory;
import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLServerSocket;
import javax.net.ssl.TrustManagerFactory;

/** Loopback peer with a fresh test identity per launch. */
final class LoopbackPeer {
    static void start(File cache) {
        File file = new File(cache, "loopback.bin");
        File port = new File(cache, "loopback.port");
        if (!file.exists()) return; // The renderer recovery launch does not run service tests.
        try (DataInputStream in = new DataInputStream(new FileInputStream(file))) {
            Files.delete(file.toPath());
            byte[] key = new byte[in.readInt()];
            in.readFully(key);
            Certificate certificate = CertificateFactory.getInstance("X.509").generateCertificate(in);
            KeyStore keys = KeyStore.getInstance("PKCS12");
            keys.load(null);
            char[] password = java.util.UUID.randomUUID().toString().toCharArray();
            keys.setKeyEntry("server", KeyFactory.getInstance("EC").generatePrivate(new PKCS8EncodedKeySpec(key)),
                             password, new Certificate[] {certificate});
            try (FileOutputStream archive = new FileOutputStream(new File(cache, "identity.bin"))) {
                archive.write(new String(password).getBytes(StandardCharsets.US_ASCII));
                archive.write('\n');
                keys.store(archive, password);
            }
            KeyManagerFactory managers = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm());
            managers.init(keys, password);
            SSLContext server = SSLContext.getInstance("TLS");
            server.init(managers.getKeyManagers(), null, null);

            // The client in this process trusts only the ephemeral peer, with the usual hostname check.
            KeyStore anchors = KeyStore.getInstance(KeyStore.getDefaultType());
            anchors.load(null);
            anchors.setCertificateEntry("loopback", certificate);
            TrustManagerFactory trust = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm());
            trust.init(anchors);
            SSLContext client = SSLContext.getInstance("TLS");
            client.init(null, trust.getTrustManagers(), null);
            SSLContext.setDefault(client);

            SSLServerSocket listener = (SSLServerSocket) server.getServerSocketFactory()
                    .createServerSocket(0, 1, InetAddress.getByName("127.0.0.1"));
            listener.setSoTimeout(60000);
            Files.write(port.toPath(), Integer.toString(listener.getLocalPort()).getBytes(StandardCharsets.US_ASCII));
            new Thread(() -> serve(listener), "test-loopback").start();
        } catch (GeneralSecurityException | IOException error) {
            throw new IllegalStateException("Loopback setup failed", error);
        }
    }

    private static void serve(SSLServerSocket socket) {
        try (SSLServerSocket listener = socket) {
            // Disconnect during the first handshake. The next connection must still succeed.
            listener.accept().close();
            exchange(listener);
        } catch (IOException error) {
            Log.e("EmulatorTests", "[suite] FAIL loopback handshake or exchange", error);
        }
    }

    private static void exchange(SSLServerSocket listener) throws IOException {
        try (Socket peer = listener.accept()) {
            peer.setSoTimeout(10000);
            DataInputStream input = new DataInputStream(peer.getInputStream());
            if (input.readInt() != 0x0001feff) throw new IOException("Wrong request");
            peer.getOutputStream().write(new byte[] {42, -1, 0, 7});
        }
    }
}
