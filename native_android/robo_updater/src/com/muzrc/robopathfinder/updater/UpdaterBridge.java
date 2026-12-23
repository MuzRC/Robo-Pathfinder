package com.muzrc.robopathfinder.updater;

import android.app.Activity;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.os.PowerManager;
import android.provider.Settings;
import android.util.Log;

import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;
import java.security.MessageDigest;
import java.util.Locale;

/**
 * Thread-safe shared state, SHA-256 verifier & installer handoff bridge between
 * ApkDownloadService and RoboUpdaterPlugin (Godot 4 plugin v2).
 */
public final class UpdaterBridge {
    private static final String TAG = "RoboUpdater";
    public static final String PREFS_NAME = "robo_updater_prefs";
    public static final String KEY_PENDING_APK_PATH = "pending_apk_path";
    public static final String KEY_PENDING_APK_CODE = "pending_apk_code";
    public static final String KEY_PENDING_APK_SHA256 = "pending_apk_sha256";
    public static final String KEY_PENDING_AUTO_INSTALL = "pending_auto_install";
    public static final String KEY_PART_URL = "part_url";
    public static final String KEY_PART_EXPECTED_SIZE = "part_expected_size";
    public static final String KEY_PART_EXPECTED_SHA256 = "part_expected_sha256";
    public static final String KEY_PART_FILE_NAME = "part_file_name";
    public static final String KEY_LAST_STATE_JSON = "last_state_json";

    public static final String PART_FILE_NAME = "update_download.apk.part";
    private static final long MIN_APK_BYTES = 1048576L;
    private static final long INSTALL_DEBOUNCE_MS = 2500L;
    private static final long STALE_APK_AGE_MS = 7L * 24L * 60L * 60L * 1000L;
    private static final int HASH_BUFFER_BYTES = 65536;

    public interface EventListener {
        void onUpdaterEvent(String jsonPayload);
    }

    private static final Object LOCK = new Object();
    private static final Handler MAIN_HANDLER = new Handler(Looper.getMainLooper());
    private static EventListener sListener = null;
    private static volatile boolean sAppForeground = true;
    private static volatile boolean sDownloading = false;
    private static volatile boolean sVerifyingPending = false;
    private static volatile long sLastInstallLaunchMs = 0L;
    private static String sLastStateJson = "{\"event\":\"idle\"}";

    private UpdaterBridge() {
    }

    public static void setListener(EventListener listener) {
        synchronized (LOCK) {
            sListener = listener;
        }
    }

    public static void setAppForeground(boolean isForeground) {
        sAppForeground = isForeground;
    }

    public static boolean isAppForeground() {
        return sAppForeground;
    }

    public static void setDownloading(boolean downloading) {
        sDownloading = downloading;
    }

    public static boolean isDownloading() {
        return sDownloading;
    }

    public static boolean isScreenInteractive(Context context) {
        try {
            PowerManager pm = (PowerManager) context.getSystemService(Context.POWER_SERVICE);
            if (pm != null) {
                return pm.isInteractive();
            }
        } catch (Throwable t) {
            Log.w(TAG, "Gagal semak status skrin: " + t.getMessage());
        }
        return false;
    }

    public static SharedPreferences prefs(Context context) {
        return context.getApplicationContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
    }

    public static File getUpdatesDir(Context context) {
        File dir = context.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
        if (dir == null) {
            dir = new File(context.getFilesDir(), "updates");
        }
        if (!dir.exists()) {
            dir.mkdirs();
        }
        return dir;
    }

    public static String sanitizeApkFileName(String rawName) {
        String name = (rawName == null) ? "" : rawName.trim();
        name = name.replaceAll("[^a-zA-Z0-9._-]", "_");
        while (name.contains("..")) {
            name = name.replace("..", "_");
        }
        if (name.isEmpty()) {
            name = "RoboPathfinder-update.apk";
        }
        if (!name.toLowerCase(Locale.ROOT).endsWith(".apk")) {
            name = name + ".apk";
        }
        return name;
    }

    public static String normalizeSha256(String rawHash) {
        if (rawHash == null) {
            return "";
        }
        return rawHash.trim().toLowerCase(Locale.ROOT);
    }

    public static boolean isValidSha256Hex(String rawHash) {
        String norm = normalizeSha256(rawHash);
        if (norm.length() != 64) {
            return false;
        }
        for (int i = 0; i < 64; i++) {
            char c = norm.charAt(i);
            boolean isHex = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f');
            if (!isHex) {
                return false;
            }
        }
        return true;
    }

    private static byte[] hexToBytes(String hex) {
        int len = hex.length();
        byte[] out = new byte[len / 2];
        for (int i = 0; i < len; i += 2) {
            int hi = Character.digit(hex.charAt(i), 16);
            int lo = Character.digit(hex.charAt(i + 1), 16);
            out[i / 2] = (byte) ((hi << 4) + lo);
        }
        return out;
    }

    private static String bytesToHex(byte[] bytes) {
        char[] hexChars = "0123456789abcdef".toCharArray();
        char[] out = new char[bytes.length * 2];
        for (int i = 0; i < bytes.length; i++) {
            int v = bytes[i] & 0xFF;
            out[i * 2] = hexChars[v >>> 4];
            out[i * 2 + 1] = hexChars[v & 0x0F];
        }
        return new String(out);
    }

    public static String computeFileSha256(File file) {
        if (file == null || !file.exists() || !file.isFile()) {
            return "";
        }
        FileInputStream fis = null;
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            fis = new FileInputStream(file);
            byte[] buf = new byte[HASH_BUFFER_BYTES];
            int read;
            while ((read = fis.read(buf)) != -1) {
                md.update(buf, 0, read);
            }
            return bytesToHex(md.digest());
        } catch (Throwable t) {
            Log.e(TAG, "Gagal mengira SHA-256: " + t.getMessage());
            return "";
        } finally {
            if (fis != null) {
                try {
                    fis.close();
                } catch (Throwable ignored) {
                }
            }
        }
    }

    /**
     * Verify file SHA-256 using constant-time byte comparison.
     * If expectedSha256 is empty, returns true for backward compatibility with older releases.
     * If expectedSha256 is non-empty but malformed, fails closed (returns false).
     */
    public static boolean verifyFileSha256(File file, String expectedSha256) {
        String normExpected = normalizeSha256(expectedSha256);
        if (normExpected.isEmpty()) {
            return true;
        }
        if (!isValidSha256Hex(normExpected)) {
            return false;
        }
        String actual = computeFileSha256(file);
        if (!isValidSha256Hex(actual)) {
            return false;
        }
        return MessageDigest.isEqual(hexToBytes(actual), hexToBytes(normExpected));
    }

    public static boolean isAllowedHttpsUrl(String rawUrl) {
        if (rawUrl == null) {
            return false;
        }
        String trimmed = rawUrl.trim();
        if (!trimmed.toLowerCase(Locale.ROOT).startsWith("https://")) {
            return false;
        }
        try {
            Uri uri = Uri.parse(trimmed);
            String scheme = uri.getScheme();
            String host = uri.getHost();
            if (scheme == null || host == null) {
                return false;
            }
            if (!"https".equalsIgnoreCase(scheme)) {
                return false;
            }
            String hl = host.toLowerCase(Locale.ROOT);
            return hl.equals("github.com")
                    || hl.endsWith(".github.com")
                    || hl.equals("raw.githubusercontent.com")
                    || hl.endsWith(".githubusercontent.com");
        } catch (Throwable t) {
            return false;
        }
    }

    public static long getInstalledVersionCode(Context context) {
        try {
            PackageManager pm = context.getPackageManager();
            PackageInfo info = pm.getPackageInfo(context.getPackageName(), 0);
            if (Build.VERSION.SDK_INT >= 28) {
                return info.getLongVersionCode();
            }
            return (long) info.versionCode;
        } catch (Throwable t) {
            return 1L;
        }
    }

    public static String getInstalledVersionName(Context context) {
        try {
            PackageManager pm = context.getPackageManager();
            PackageInfo info = pm.getPackageInfo(context.getPackageName(), 0);
            return (info.versionName != null && !info.versionName.isEmpty()) ? info.versionName : "1.0.0";
        } catch (Throwable t) {
            return "1.0.0";
        }
    }

    public static String getInstalledVersionInfoJson(Context context) {
        try {
            JSONObject obj = new JSONObject();
            obj.put("versionName", getInstalledVersionName(context));
            obj.put("versionCode", getInstalledVersionCode(context));
            obj.put("packageName", context.getPackageName());
            return obj.toString();
        } catch (Throwable t) {
            return "{\"versionName\":\"1.0.0\",\"versionCode\":1}";
        }
    }

    public static boolean canRequestPackageInstalls(Context context) {
        if (Build.VERSION.SDK_INT >= 26) {
            try {
                return context.getPackageManager().canRequestPackageInstalls();
            } catch (Throwable t) {
                return false;
            }
        }
        return true;
    }

    public static boolean openInstallPermissionSettings(Context context, Activity activity) {
        if (Build.VERSION.SDK_INT < 26) {
            return true;
        }
        try {
            Intent intent = new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES);
            intent.setData(Uri.parse("package:" + context.getPackageName()));
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            if (activity != null) {
                activity.startActivity(intent);
            } else {
                context.startActivity(intent);
            }
            return true;
        } catch (Throwable t) {
            Log.e(TAG, "Gagal membuka tetapan sumber tidak diketahui: " + t.getMessage());
            return false;
        }
    }

    public static boolean isValidApkFile(File file, long expectedSize) {
        if (file == null || !file.exists() || !file.isFile()) {
            return false;
        }
        long len = file.length();
        if (len < MIN_APK_BYTES) {
            return false;
        }
        if (expectedSize > 0L && len != expectedSize) {
            return false;
        }
        FileInputStream fis = null;
        try {
            fis = new FileInputStream(file);
            byte[] header = new byte[4];
            int read = fis.read(header);
            if (read < 4) {
                return false;
            }
            // APK/ZIP magic header: 0x50 0x4B 0x03 0x04
            return header[0] == 0x50 && header[1] == 0x4B && header[2] == 0x03 && header[3] == 0x04;
        } catch (Throwable t) {
            return false;
        } finally {
            if (fis != null) {
                try {
                    fis.close();
                } catch (Throwable ignored) {
                }
            }
        }
    }

    public static String getAuthority(Context context) {
        return context.getPackageName() + ".roboupdater.provider";
    }

    public static Intent buildInstallIntent(Context context, File apkFile) {
        Uri apkUri = UpdaterFileProvider.getUriForFile(context, getAuthority(context), apkFile);
        Intent intent = new Intent(Intent.ACTION_VIEW);
        intent.setDataAndType(apkUri, "application/vnd.android.package-archive");
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        intent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP);
        intent.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP);
        return intent;
    }

    public static PendingIntent buildInstallNotificationPendingIntent(Context context, File apkFile) {
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= 23) {
            flags |= PendingIntent.FLAG_IMMUTABLE;
        }
        if (canRequestPackageInstalls(context) && apkFile != null && apkFile.exists()) {
            try {
                Intent installIntent = buildInstallIntent(context, apkFile);
                return PendingIntent.getActivity(context, 4201, installIntent, flags);
            } catch (Throwable t) {
                Log.w(TAG, "Gagal bina PendingIntent pemasang: " + t.getMessage());
            }
        }
        Intent launchIntent = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
        if (launchIntent == null) {
            launchIntent = new Intent();
        }
        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        return PendingIntent.getActivity(context, 4202, launchIntent, flags);
    }

    public static void savePendingApk(Context context, String apkPath, long targetVersionCode, String sha256Hex, boolean autoInstallOnResume) {
        prefs(context).edit()
                .putString(KEY_PENDING_APK_PATH, apkPath)
                .putLong(KEY_PENDING_APK_CODE, targetVersionCode)
                .putString(KEY_PENDING_APK_SHA256, normalizeSha256(sha256Hex))
                .putBoolean(KEY_PENDING_AUTO_INSTALL, autoInstallOnResume)
                .apply();
    }

    public static void clearPendingApk(Context context) {
        prefs(context).edit()
                .remove(KEY_PENDING_APK_PATH)
                .remove(KEY_PENDING_APK_CODE)
                .remove(KEY_PENDING_APK_SHA256)
                .putBoolean(KEY_PENDING_AUTO_INSTALL, false)
                .apply();
    }

    public static File getPendingApkFile(Context context) {
        String path = prefs(context).getString(KEY_PENDING_APK_PATH, "");
        if (path == null || path.isEmpty()) {
            return null;
        }
        File f = new File(path);
        if (!f.exists() || !f.isFile()) {
            clearPendingApk(context);
            return null;
        }
        return f;
    }

    public static void cleanOldApks(Context context) {
        try {
            File dir = getUpdatesDir(context);
            long installedCode = getInstalledVersionCode(context);
            long pendingCode = prefs(context).getLong(KEY_PENDING_APK_CODE, 0L);
            String pendingPath = prefs(context).getString(KEY_PENDING_APK_PATH, "");
            boolean keepPending = (pendingCode > installedCode) && pendingPath != null && !pendingPath.isEmpty();

            if (!keepPending && pendingPath != null && !pendingPath.isEmpty()) {
                clearPendingApk(context);
            }

            File[] files = dir.listFiles();
            if (files == null) {
                return;
            }
            long now = System.currentTimeMillis();
            for (File f : files) {
                if (f == null || !f.isFile()) {
                    continue;
                }
                String lower = f.getName().toLowerCase(Locale.ROOT);
                boolean isPart = lower.endsWith(".part");
                boolean isApk = lower.endsWith(".apk");
                if (isPart && !sDownloading) {
                    boolean tooOld = (now - f.lastModified()) > STALE_APK_AGE_MS;
                    if (tooOld) {
                        f.delete();
                    }
                } else if (isApk) {
                    boolean isCurrentPending = keepPending && f.getAbsolutePath().equals(pendingPath);
                    boolean tooOld = (now - f.lastModified()) > STALE_APK_AGE_MS;
                    if (!isCurrentPending || tooOld) {
                        f.delete();
                        if (isCurrentPending && tooOld) {
                            clearPendingApk(context);
                        }
                    }
                }
            }
        } catch (Throwable t) {
            Log.w(TAG, "Ralat semasa membersihkan APK lama: " + t.getMessage());
        }
    }

    public static void emitEvent(Context context, String jsonPayload) {
        synchronized (LOCK) {
            sLastStateJson = jsonPayload;
        }
        if (context != null) {
            prefs(context).edit().putString(KEY_LAST_STATE_JSON, jsonPayload).apply();
        }
        final EventListener listener;
        synchronized (LOCK) {
            listener = sListener;
        }
        if (listener != null) {
            MAIN_HANDLER.post(new Runnable() {
                @Override
                public void run() {
                    try {
                        listener.onUpdaterEvent(jsonPayload);
                    } catch (Throwable t) {
                        Log.w(TAG, "Gagal hantar event ke Godot: " + t.getMessage());
                    }
                }
            });
        }
    }

    public static void emitSimple(Context context, String event, String message) {
        try {
            JSONObject obj = new JSONObject();
            obj.put("event", event);
            obj.put("message", message);
            emitEvent(context, obj.toString());
        } catch (Throwable ignored) {
        }
    }

    public static void emitStatusWithSha(Context context, String event, String message, boolean shaVerified) {
        try {
            JSONObject obj = new JSONObject();
            obj.put("event", event);
            obj.put("message", message);
            obj.put("sha256_verified", shaVerified);
            emitEvent(context, obj.toString());
        } catch (Throwable ignored) {
        }
    }

    public static void emitProgress(Context context, long downloaded, long total, float percent, float speedBps, String message) {
        try {
            JSONObject obj = new JSONObject();
            obj.put("event", "progress");
            obj.put("downloaded", downloaded);
            obj.put("total", total);
            obj.put("percent", (double) percent);
            obj.put("speed_bps", (double) speedBps);
            obj.put("message", message);
            emitEvent(context, obj.toString());
        } catch (Throwable ignored) {
        }
    }

    public static String getCurrentStateJson(Context context) {
        synchronized (LOCK) {
            try {
                String base = sLastStateJson;
                if ((base == null || base.isEmpty() || base.contains("\"idle\"")) && context != null) {
                    String saved = prefs(context).getString(KEY_LAST_STATE_JSON, "");
                    if (saved != null && !saved.isEmpty()) {
                        base = saved;
                    }
                }
                JSONObject obj = (base != null && !base.isEmpty()) ? new JSONObject(base) : new JSONObject();
                obj.put("is_downloading", sDownloading);
                if (context != null) {
                    File pending = getPendingApkFile(context);
                    obj.put("has_pending_apk", pending != null);
                    obj.put("can_install", canRequestPackageInstalls(context));
                    obj.put("pending_apk_code", prefs(context).getLong(KEY_PENDING_APK_CODE, 0L));
                    obj.put("pending_apk_sha256", prefs(context).getString(KEY_PENDING_APK_SHA256, ""));
                }
                return obj.toString();
            } catch (Throwable t) {
                return "{\"event\":\"idle\",\"is_downloading\":" + sDownloading + "}";
            }
        }
    }

    /**
     * Verify cached pending APK SHA-256 on a background thread so UI never freezes
     * during onMainResume() or manual install taps.
     */
    public static void verifyPendingApkAndLaunchAsync(final Context context, final File apkFile, final String expectedSha256, final boolean userTriggered) {
        if (context == null || apkFile == null || sVerifyingPending) {
            return;
        }
        final Context appCtx = context.getApplicationContext();
        sVerifyingPending = true;
        new Thread(new Runnable() {
            @Override
            public void run() {
                try {
                    if (!isValidApkFile(apkFile, 0L)) {
                        apkFile.delete();
                        clearPendingApk(appCtx);
                        emitSimple(appCtx, "error", "Fail APK sedia ada rosak dan telah dipadam. Sila muat turun semula.");
                        return;
                    }
                    String normExpected = normalizeSha256(expectedSha256);
                    if (!normExpected.isEmpty() && !verifyFileSha256(apkFile, normExpected)) {
                        apkFile.delete();
                        clearPendingApk(appCtx);
                        emitSimple(appCtx, "error", "Pengesahan SHA-256 APK gagal! Fail dipadam demi keselamatan. Sila muat turun semula.");
                        return;
                    }
                    launchInstallerSafely(appCtx, apkFile, userTriggered);
                } finally {
                    sVerifyingPending = false;
                }
            }
        }, "RoboApkVerifyPending").start();
    }

    /**
     * Launch package installer safely on MainLooper with short delay so Godot finishes
     * painting the 100% progress frame cleanly and avoids black-screen/install-freeze.
     */
    public static boolean launchInstallerSafely(final Context context, final File apkFile, final boolean userTriggered) {
        if (context == null || apkFile == null || !apkFile.exists()) {
            return false;
        }
        if (!canRequestPackageInstalls(context)) {
            prefs(context).edit().putBoolean(KEY_PENDING_AUTO_INSTALL, true).apply();
            emitSimple(context, "permission_needed", "Benarkan kebenaran 'Pasang aplikasi tidak diketahui' untuk meneruskan pemasangan APK secara automatik.");
            if (userTriggered) {
                openInstallPermissionSettings(context, null);
            }
            return false;
        }

        long now = System.currentTimeMillis();
        if (!userTriggered && (now - sLastInstallLaunchMs) < INSTALL_DEBOUNCE_MS) {
            return true;
        }
        sLastInstallLaunchMs = now;
        prefs(context).edit().putBoolean(KEY_PENDING_AUTO_INSTALL, false).apply();

        emitSimple(context, "installing", "Membuka pemasang APK sistem...");

        final Context appCtx = context.getApplicationContext();
        MAIN_HANDLER.postDelayed(new Runnable() {
            @Override
            public void run() {
                try {
                    Intent installIntent = buildInstallIntent(appCtx, apkFile);
                    appCtx.startActivity(installIntent);
                } catch (Throwable t) {
                    Log.e(TAG, "Gagal melancarkan pemasang APK: " + t.getMessage());
                    emitSimple(appCtx, "error", "Gagal membuka pemasang APK: " + t.getMessage());
                }
            }
        }, 350L);
        return true;
    }
}
