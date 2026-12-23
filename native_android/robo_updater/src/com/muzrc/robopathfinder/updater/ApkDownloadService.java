package com.muzrc.robopathfinder.updater;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.ServiceInfo;
import android.graphics.drawable.Icon;
import android.net.wifi.WifiManager;
import android.os.Build;
import android.os.IBinder;
import android.os.PowerManager;
import android.util.Log;

import java.io.BufferedInputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.RandomAccessFile;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.Locale;

/**
 * Foreground Service (dataSync) that keeps APK downloads running continuously
 * even when the phone screen is turned off or the game is minimized, with
 * background SHA-256 verification before auto-install handoff.
 */
public class ApkDownloadService extends Service {
    private static final String TAG = "ApkDownloadService";

    public static final String ACTION_START = "com.muzrc.robopathfinder.updater.ACTION_START";
    public static final String ACTION_CANCEL = "com.muzrc.robopathfinder.updater.ACTION_CANCEL";

    public static final String EXTRA_URL = "extra_url";
    public static final String EXTRA_FILE_NAME = "extra_file_name";
    public static final String EXTRA_EXPECTED_SIZE = "extra_expected_size";
    public static final String EXTRA_TARGET_VERSION_CODE = "extra_target_version_code";
    public static final String EXTRA_EXPECTED_SHA256 = "extra_expected_sha256";

    private static final String CHANNEL_PROGRESS_ID = "robo_updater_progress";
    private static final String CHANNEL_DONE_ID = "robo_updater_done";
    private static final int NOTIF_ID_PROGRESS = 9201;
    private static final int NOTIF_ID_DONE = 9202;

    private static final int CONNECT_TIMEOUT_MS = 20000;
    private static final int READ_TIMEOUT_MS = 30000;
    private static final int MAX_REDIRECTS = 8;
    private static final long WAKELOCK_TIMEOUT_MS = 20L * 60L * 1000L;

    private volatile boolean mCancelRequested = false;
    private volatile HttpURLConnection mActiveConn = null;
    private Thread mWorkerThread = null;
    private NotificationManager mNotifMgr = null;

    @Override
    public void onCreate() {
        super.onCreate();
        mNotifMgr = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        createNotificationChannels();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent == null) {
            stopSelf(startId);
            return START_NOT_STICKY;
        }
        String action = intent.getAction();
        if (ACTION_CANCEL.equals(action)) {
            cancelDownload();
            stopForegroundCompat();
            stopSelf(startId);
            return START_NOT_STICKY;
        }

        if (ACTION_START.equals(action)) {
            final String url = intent.getStringExtra(EXTRA_URL);
            final String fileName = UpdaterBridge.sanitizeApkFileName(intent.getStringExtra(EXTRA_FILE_NAME));
            final long expectedSize = intent.getLongExtra(EXTRA_EXPECTED_SIZE, 0L);
            final long targetVerCode = intent.getLongExtra(EXTRA_TARGET_VERSION_CODE, 0L);
            final String expectedSha = UpdaterBridge.normalizeSha256(intent.getStringExtra(EXTRA_EXPECTED_SHA256));

            startForegroundCompat(buildProgressNotification("Menyediakan muat turun...", 0, 100, true));

            if (!UpdaterBridge.isAllowedHttpsUrl(url)) {
                UpdaterBridge.setDownloading(false);
                UpdaterBridge.emitSimple(this, "error", "Pautan APK tidak sah atau tidak selamat.");
                postStatusNotification("Kemas Kini Gagal", "Pautan muat turun APK tidak sah.", null);
                stopForegroundCompat();
                stopSelf(startId);
                return START_NOT_STICKY;
            }

            if (!expectedSha.isEmpty() && !UpdaterBridge.isValidSha256Hex(expectedSha)) {
                UpdaterBridge.setDownloading(false);
                UpdaterBridge.emitSimple(this, "error", "Format hash SHA-256 dalam version.json tidak sah.");
                postStatusNotification("Kemas Kini Gagal", "Hash keselamatan SHA-256 tidak sah.", null);
                stopForegroundCompat();
                stopSelf(startId);
                return START_NOT_STICKY;
            }

            if (mWorkerThread != null && mWorkerThread.isAlive()) {
                return START_NOT_STICKY;
            }

            mCancelRequested = false;
            UpdaterBridge.setDownloading(true);
            UpdaterBridge.emitProgress(this, 0L, expectedSize, expectedSize > 0 ? 0.0f : -1.0f, 0.0f, "Memulakan muat turun latar belakang...");

            mWorkerThread = new Thread(new Runnable() {
                @Override
                public void run() {
                    runDownloadLoop(url, fileName, expectedSize, targetVerCode, expectedSha);
                }
            }, "RoboApkDownloader");
            mWorkerThread.start();
        }
        return START_NOT_STICKY;
    }

    // Android 15+ (API 35) dataSync timeout guard (no @Override for SDK < 35 compatibility)
    public void onTimeout(int startId, int fgsType) {
        Log.w(TAG, "Foreground service timeout — menghentikan muat turun dengan selamat.");
        mCancelRequested = true;
        closeActiveConnection();
        UpdaterBridge.setDownloading(false);
        UpdaterBridge.emitSimple(this, "error", "Muat turun tamat had masa latar belakang. Cuba sambung semula.");
        stopForegroundCompat();
        stopSelf(startId);
    }

    @Override
    public void onDestroy() {
        mCancelRequested = true;
        closeActiveConnection();
        UpdaterBridge.setDownloading(false);
        super.onDestroy();
    }

    private void clearPartPrefs(SharedPreferences prefs) {
        prefs.edit()
                .remove(UpdaterBridge.KEY_PART_URL)
                .remove(UpdaterBridge.KEY_PART_EXPECTED_SIZE)
                .remove(UpdaterBridge.KEY_PART_EXPECTED_SHA256)
                .remove(UpdaterBridge.KEY_PART_FILE_NAME)
                .apply();
    }

    private void cancelDownload() {
        mCancelRequested = true;
        closeActiveConnection();
        try {
            File partFile = new File(UpdaterBridge.getUpdatesDir(this), UpdaterBridge.PART_FILE_NAME);
            if (partFile.exists()) {
                partFile.delete();
            }
            clearPartPrefs(UpdaterBridge.prefs(this));
        } catch (Throwable ignored) {
        }
        UpdaterBridge.setDownloading(false);
        UpdaterBridge.emitSimple(this, "cancelled", "Muat turun APK dibatalkan.");
    }

    private void closeActiveConnection() {
        HttpURLConnection conn = mActiveConn;
        if (conn != null) {
            try {
                conn.disconnect();
            } catch (Throwable ignored) {
            }
        }
    }

    private void runDownloadLoop(String originalUrl, String fileName, long expectedSize, long targetVerCode, String expectedSha) {
        PowerManager.WakeLock wakeLock = null;
        WifiManager.WifiLock wifiLock = null;
        SharedPreferences prefs = UpdaterBridge.prefs(this);
        try {
            PowerManager pm = (PowerManager) getSystemService(Context.POWER_SERVICE);
            if (pm != null) {
                wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "RoboPathfinder:ApkDownloadLock");
                wakeLock.setReferenceCounted(false);
                wakeLock.acquire(WAKELOCK_TIMEOUT_MS);
            }
            try {
                WifiManager wm = (WifiManager) getApplicationContext().getSystemService(Context.WIFI_SERVICE);
                if (wm != null) {
                    int mode = (Build.VERSION.SDK_INT >= 29)
                            ? WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                            : WifiManager.WIFI_MODE_FULL_HIGH_PERF;
                    wifiLock = wm.createWifiLock(mode, "RoboPathfinder:ApkWifiLock");
                    wifiLock.setReferenceCounted(false);
                    wifiLock.acquire();
                }
            } catch (Throwable ignored) {
            }

            File updatesDir = UpdaterBridge.getUpdatesDir(this);
            File partFile = new File(updatesDir, UpdaterBridge.PART_FILE_NAME);
            File finalFile = new File(updatesDir, fileName);

            String savedPartUrl = prefs.getString(UpdaterBridge.KEY_PART_URL, "");
            String savedPartSha = UpdaterBridge.normalizeSha256(prefs.getString(UpdaterBridge.KEY_PART_EXPECTED_SHA256, ""));
            long existingBytes = 0L;
            boolean canResume = partFile.exists()
                    && originalUrl.equals(savedPartUrl)
                    && expectedSha.equals(savedPartSha);

            if (canResume) {
                long partLen = partFile.length();
                if (partLen > 0L && (expectedSize <= 0L || partLen < expectedSize)) {
                    existingBytes = partLen;
                } else {
                    partFile.delete();
                }
            } else if (partFile.exists()) {
                partFile.delete();
            }

            prefs.edit()
                    .putString(UpdaterBridge.KEY_PART_URL, originalUrl)
                    .putLong(UpdaterBridge.KEY_PART_EXPECTED_SIZE, expectedSize)
                    .putString(UpdaterBridge.KEY_PART_EXPECTED_SHA256, expectedSha)
                    .putString(UpdaterBridge.KEY_PART_FILE_NAME, fileName)
                    .apply();

            boolean retried416 = false;
            boolean downloadedOk = false;

            while (!downloadedOk && !mCancelRequested) {
                HttpURLConnection conn = openWithRedirects(originalUrl, existingBytes);
                mActiveConn = conn;
                int code = conn.getResponseCode();

                if (code == 416 && !retried416) {
                    retried416 = true;
                    conn.disconnect();
                    mActiveConn = null;
                    if (partFile.exists()) {
                        partFile.delete();
                    }
                    existingBytes = 0L;
                    continue;
                }

                boolean isPartial = (code == HttpURLConnection.HTTP_PARTIAL);
                if (code != HttpURLConnection.HTTP_OK && !isPartial) {
                    conn.disconnect();
                    mActiveConn = null;
                    throw new RuntimeException("Pelayan memulangkan ralat HTTP " + code);
                }

                long contentLen = getContentLengthCompat(conn);
                long totalBytes = expectedSize;
                if (contentLen > 0L) {
                    totalBytes = isPartial ? (existingBytes + contentLen) : contentLen;
                }

                long bytesWritten = isPartial ? existingBytes : 0L;
                InputStream in = new BufferedInputStream(conn.getInputStream(), 65536);
                RandomAccessFile raf = null;
                OutputStream out = null;

                try {
                    if (isPartial) {
                        raf = new RandomAccessFile(partFile, "rw");
                        raf.seek(existingBytes);
                    } else {
                        out = new FileOutputStream(partFile, false);
                    }

                    byte[] buf = new byte[65536];
                    long lastUiUpdateMs = 0L;
                    long lastSpeedMs = System.currentTimeMillis();
                    long lastSpeedBytes = bytesWritten;
                    float speedBps = 0.0f;

                    int read;
                    while ((read = in.read(buf)) != -1) {
                        if (mCancelRequested) {
                            break;
                        }
                        if (raf != null) {
                            raf.write(buf, 0, read);
                        } else {
                            out.write(buf, 0, read);
                        }
                        bytesWritten += read;

                        long nowMs = System.currentTimeMillis();
                        long dtSpeed = nowMs - lastSpeedMs;
                        if (dtSpeed >= 450L) {
                            speedBps = (float) (bytesWritten - lastSpeedBytes) / ((float) dtSpeed / 1000.0f);
                            lastSpeedBytes = bytesWritten;
                            lastSpeedMs = nowMs;
                        }

                        if ((nowMs - lastUiUpdateMs) >= 250L) {
                            lastUiUpdateMs = nowMs;
                            float pct = (totalBytes > 0L) ? Math.min(100.0f, Math.max(0.0f, (bytesWritten * 100.0f) / totalBytes)) : -1.0f;
                            String label = buildProgressText(bytesWritten, totalBytes, pct, speedBps);
                            updateProgressNotification(label, totalBytes > 0L ? (int) Math.round(pct) : 0, 100, totalBytes <= 0L);
                            UpdaterBridge.emitProgress(this, bytesWritten, totalBytes, pct, speedBps, "Memuat turun APK di latar belakang...");
                        }
                    }

                    if (raf != null) {
                        raf.getFD().sync();
                    } else if (out != null) {
                        out.flush();
                    }
                } finally {
                    try { in.close(); } catch (Throwable ignored) {}
                    if (raf != null) { try { raf.close(); } catch (Throwable ignored) {} }
                    if (out != null) { try { out.close(); } catch (Throwable ignored) {} }
                    conn.disconnect();
                    mActiveConn = null;
                }

                if (mCancelRequested) {
                    return;
                }

                if (totalBytes > 0L && bytesWritten < totalBytes) {
                    throw new RuntimeException("Muat turun terputus (" + bytesWritten + "/" + totalBytes + " bait). Tekan Cuba Lagi untuk sambung.");
                }
                downloadedOk = true;
            }

            if (mCancelRequested) {
                return;
            }

            UpdaterBridge.emitSimple(this, "verifying", "Mengesahkan integriti & SHA-256 fail APK...");
            updateProgressNotification("Mengesahkan integriti SHA-256...", 100, 100, true);

            if (!UpdaterBridge.isValidApkFile(partFile, expectedSize)) {
                partFile.delete();
                clearPartPrefs(prefs);
                throw new RuntimeException("Fail APK yang dimuat turun tidak lengkap atau rosak.");
            }

            boolean shaVerified = false;
            String verifiedSha = "";
            if (!expectedSha.isEmpty()) {
                String actualSha = UpdaterBridge.computeFileSha256(partFile);
                if (!UpdaterBridge.verifyFileSha256(partFile, expectedSha)) {
                    partFile.delete();
                    clearPartPrefs(prefs);
                    throw new RuntimeException("Pengesahan SHA-256 APK gagal! Fail dipadam demi keselamatan.");
                }
                shaVerified = true;
                verifiedSha = actualSha;
            } else {
                verifiedSha = UpdaterBridge.computeFileSha256(partFile);
            }

            if (finalFile.exists()) {
                finalFile.delete();
            }
            if (!partFile.renameTo(finalFile)) {
                throw new RuntimeException("Gagal menamakan fail APK dalam storan.");
            }

            clearPartPrefs(prefs);

            UpdaterBridge.setDownloading(false);
            UpdaterBridge.savePendingApk(this, finalFile.getAbsolutePath(), targetVerCode, verifiedSha, true);

            boolean canAutoLaunch = UpdaterBridge.isAppForeground() && UpdaterBridge.isScreenInteractive(this);
            PendingIntent donePi = UpdaterBridge.buildInstallNotificationPendingIntent(this, finalFile);

            if (!UpdaterBridge.canRequestPackageInstalls(this)) {
                postStatusNotification(
                        "Kemas Kini Siap — Perlu Kebenaran",
                        "Ketuk untuk benarkan pemasangan APK Robo Pathfinder.",
                        donePi
                );
                UpdaterBridge.emitStatusWithSha(this, "permission_needed", "APK siap! Benarkan 'Pasang aplikasi tidak diketahui' untuk teruskan pemasangan.", shaVerified);
                if (canAutoLaunch) {
                    UpdaterBridge.openInstallPermissionSettings(this, null);
                }
            } else if (canAutoLaunch) {
                postStatusNotification(
                        "Kemas Kini Siap Dipasang",
                        "Membuka pemasang APK Robo Pathfinder...",
                        donePi
                );
                String okMsg = shaVerified
                        ? "APK disahkan (SHA-256 ✓)! Membuka pemasang secara automatik..."
                        : "APK siap dimuat turun! Membuka pemasang secara automatik...";
                UpdaterBridge.emitStatusWithSha(this, "completed", okMsg, shaVerified);
                UpdaterBridge.launchInstallerSafely(this, finalFile, false);
            } else {
                postStatusNotification(
                        "Kemas Kini Robo Pathfinder Siap!",
                        "Ketuk di sini untuk memasang versi baharu sekarang.",
                        donePi
                );
                String bgMsg = shaVerified
                        ? "APK disahkan (SHA-256 ✓)! Ketuk notifikasi atau buka aplikasi untuk memasang."
                        : "APK siap dimuat turun! Ketuk notifikasi atau buka aplikasi untuk memasang.";
                UpdaterBridge.emitStatusWithSha(this, "ready_background", bgMsg, shaVerified);
            }
        } catch (Throwable t) {
            Log.e(TAG, "Ralat muat turun APK: " + t.getMessage());
            UpdaterBridge.setDownloading(false);
            if (!mCancelRequested) {
                String msg = (t.getMessage() != null && !t.getMessage().isEmpty())
                        ? t.getMessage()
                        : "Ralat rangkaian semasa memuat turun APK.";
                UpdaterBridge.emitSimple(this, "error", msg);
                postStatusNotification("Muat Turun Kemas Kini Gagal", msg, null);
            }
        } finally {
            mActiveConn = null;
            UpdaterBridge.setDownloading(false);
            if (wifiLock != null && wifiLock.isHeld()) {
                try { wifiLock.release(); } catch (Throwable ignored) {}
            }
            if (wakeLock != null && wakeLock.isHeld()) {
                try { wakeLock.release(); } catch (Throwable ignored) {}
            }
            stopForegroundCompat();
            stopSelf();
        }
    }

    private HttpURLConnection openWithRedirects(String startUrl, long rangeStart) throws Exception {
        String currentUrl = startUrl;
        for (int i = 0; i <= MAX_REDIRECTS; i++) {
            if (!UpdaterBridge.isAllowedHttpsUrl(currentUrl)) {
                throw new RuntimeException("Pautan redirect tidak dibenarkan: keselamatan HTTPS gagal.");
            }
            URL url = new URL(currentUrl);
            HttpURLConnection conn = (HttpURLConnection) url.openConnection();
            conn.setInstanceFollowRedirects(false);
            conn.setConnectTimeout(CONNECT_TIMEOUT_MS);
            conn.setReadTimeout(READ_TIMEOUT_MS);
            conn.setRequestMethod("GET");
            conn.setRequestProperty("User-Agent", "RoboPathfinder-NativeUpdater/1.1");
            conn.setRequestProperty("Accept-Encoding", "identity");
            if (rangeStart > 0L) {
                conn.setRequestProperty("Range", "bytes=" + rangeStart + "-");
            }
            conn.connect();

            int code = conn.getResponseCode();
            if (code == 301 || code == 302 || code == 303 || code == 307 || code == 308) {
                String loc = conn.getHeaderField("Location");
                conn.disconnect();
                if (loc == null || loc.trim().isEmpty()) {
                    throw new RuntimeException("Redirect HTTP tanpa pautan destinasi.");
                }
                currentUrl = new URL(url, loc.trim()).toString();
                continue;
            }
            return conn;
        }
        throw new RuntimeException("Terlalu banyak redirect semasa memuat turun APK.");
    }

    private long getContentLengthCompat(HttpURLConnection conn) {
        if (Build.VERSION.SDK_INT >= 24) {
            return conn.getContentLengthLong();
        }
        return (long) conn.getContentLength();
    }

    private String buildProgressText(long downloaded, long total, float pct, float speedBps) {
        String dlStr = formatBytes(downloaded);
        String spd = speedBps > 10.0f ? (" • " + formatBytes((long) speedBps) + "/s") : "";
        if (total > 0L && pct >= 0.0f) {
            return String.format(Locale.US, "%d%% • %s / %s%s", Math.round(pct), dlStr, formatBytes(total), spd);
        }
        return dlStr + " dimuat turun" + spd;
    }

    private String formatBytes(long num) {
        if (num < 1024L) {
            return num + " B";
        }
        if (num < 1048576L) {
            return String.format(Locale.US, "%.1f KB", num / 1024.0);
        }
        return String.format(Locale.US, "%.2f MB", num / 1048576.0);
    }

    private void createNotificationChannels() {
        if (Build.VERSION.SDK_INT >= 26 && mNotifMgr != null) {
            NotificationChannel prog = new NotificationChannel(
                    CHANNEL_PROGRESS_ID,
                    "Muat Turun Kemas Kini",
                    NotificationManager.IMPORTANCE_LOW
            );
            prog.setDescription("Memaparkan kemajuan muat turun APK Robo Pathfinder");
            prog.setShowBadge(false);
            mNotifMgr.createNotificationChannel(prog);

            NotificationChannel done = new NotificationChannel(
                    CHANNEL_DONE_ID,
                    "Status Pemasangan Kemas Kini",
                    NotificationManager.IMPORTANCE_HIGH
            );
            done.setDescription("Memberitahu apabila kemas kini siap dipasang");
            mNotifMgr.createNotificationChannel(done);
        }
    }

    private Notification buildProgressNotification(String contentText, int progress, int max, boolean indeterminate) {
        Intent cancelIntent = new Intent(this, ApkDownloadService.class);
        cancelIntent.setAction(ACTION_CANCEL);
        int piFlags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= 23) {
            piFlags |= PendingIntent.FLAG_IMMUTABLE;
        }
        PendingIntent cancelPi = PendingIntent.getService(this, 4299, cancelIntent, piFlags);

        Intent launchIntent = getPackageManager().getLaunchIntentForPackage(getPackageName());
        if (launchIntent == null) {
            launchIntent = new Intent();
        }
        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        PendingIntent contentPi = PendingIntent.getActivity(this, 4298, launchIntent, piFlags);

        Notification.Builder builder = (Build.VERSION.SDK_INT >= 26)
                ? new Notification.Builder(this, CHANNEL_PROGRESS_ID)
                : new Notification.Builder(this);

        builder.setSmallIcon(android.R.drawable.stat_sys_download)
                .setContentTitle("Robo Pathfinder • Muat Turun Kemas Kini")
                .setContentText(contentText)
                .setContentIntent(contentPi)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setProgress(max, progress, indeterminate);

        if (Build.VERSION.SDK_INT >= 23) {
            builder.addAction(new Notification.Action.Builder((Icon) null, "Batal", cancelPi).build());
        } else {
            builder.addAction(android.R.drawable.ic_menu_close_clear_cancel, "Batal", cancelPi);
        }

        return builder.build();
    }

    private void updateProgressNotification(String contentText, int progress, int max, boolean indeterminate) {
        if (mNotifMgr == null) {
            return;
        }
        mNotifMgr.notify(NOTIF_ID_PROGRESS, buildProgressNotification(contentText, progress, max, indeterminate));
    }

    private void postStatusNotification(String title, String text, PendingIntent contentPi) {
        if (mNotifMgr == null) {
            return;
        }
        Notification.Builder builder = (Build.VERSION.SDK_INT >= 26)
                ? new Notification.Builder(this, CHANNEL_DONE_ID)
                : new Notification.Builder(this);

        builder.setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentTitle(title)
                .setContentText(text)
                .setAutoCancel(true);

        if (contentPi != null) {
            builder.setContentIntent(contentPi);
        }
        if (Build.VERSION.SDK_INT < 26) {
            builder.setPriority(Notification.PRIORITY_HIGH);
        }

        mNotifMgr.notify(NOTIF_ID_DONE, builder.build());
    }

    private void startForegroundCompat(Notification notification) {
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTIF_ID_PROGRESS, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC);
        } else {
            startForeground(NOTIF_ID_PROGRESS, notification);
        }
    }

    private void stopForegroundCompat() {
        if (Build.VERSION.SDK_INT >= 24) {
            stopForeground(STOP_FOREGROUND_REMOVE);
        } else {
            stopForeground(true);
        }
    }
}
