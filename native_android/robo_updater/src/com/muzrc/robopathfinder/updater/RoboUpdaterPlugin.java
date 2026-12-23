package com.muzrc.robopathfinder.updater;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;
import android.util.Log;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.io.File;
import java.util.HashSet;
import java.util.Set;

/**
 * Godot 4.x Android Plugin v2 exposed as singleton "RoboUpdater".
 * Registered via meta-data "org.godotengine.plugin.v2.RoboUpdater" in AndroidManifest.xml.
 */
public class RoboUpdaterPlugin extends GodotPlugin implements UpdaterBridge.EventListener {
    private static final String TAG = "RoboUpdaterPlugin";
    private static final String PLUGIN_NAME = "RoboUpdater";
    private static final String POST_NOTIFICATIONS_PERM = "android.permission.POST_NOTIFICATIONS";
    private static final int REQ_CODE_NOTIFICATIONS = 9281;

    public RoboUpdaterPlugin(Godot godot) {
        super(godot);
        UpdaterBridge.setListener(this);
        Context ctx = getSafeContext();
        if (ctx != null) {
            UpdaterBridge.cleanOldApks(ctx);
        }
    }

    @Override
    public String getPluginName() {
        return PLUGIN_NAME;
    }

    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> signals = new HashSet<>();
        signals.add(new SignalInfo("updater_event", String.class));
        return signals;
    }

    @Override
    public void onMainResume() {
        super.onMainResume();
        UpdaterBridge.setListener(this);
        UpdaterBridge.setAppForeground(true);

        Context ctx = getSafeContext();
        if (ctx == null) {
            return;
        }
        boolean autoPending = UpdaterBridge.prefs(ctx).getBoolean(UpdaterBridge.KEY_PENDING_AUTO_INSTALL, false);
        if (autoPending && UpdaterBridge.canRequestPackageInstalls(ctx)) {
            File pendingApk = UpdaterBridge.getPendingApkFile(ctx);
            long pendingCode = UpdaterBridge.prefs(ctx).getLong(UpdaterBridge.KEY_PENDING_APK_CODE, 0L);
            long currentCode = UpdaterBridge.getInstalledVersionCode(ctx);
            if (pendingApk != null && (pendingCode <= 0L || pendingCode > currentCode)) {
                String savedSha = UpdaterBridge.prefs(ctx).getString(UpdaterBridge.KEY_PENDING_APK_SHA256, "");
                UpdaterBridge.verifyPendingApkAndLaunchAsync(ctx, pendingApk, savedSha, false);
            } else {
                UpdaterBridge.clearPendingApk(ctx);
                UpdaterBridge.cleanOldApks(ctx);
            }
        }
    }

    @Override
    public void onMainPause() {
        UpdaterBridge.setAppForeground(false);
        super.onMainPause();
    }

    @Override
    public void onMainDestroy() {
        UpdaterBridge.setListener(null);
        super.onMainDestroy();
    }

    @Override
    public void onUpdaterEvent(String jsonPayload) {
        emitSignal("updater_event", jsonPayload);
    }

    private Context getSafeContext() {
        Activity act = getActivity();
        if (act != null) {
            return act.getApplicationContext();
        }
        return null;
    }

    @UsedByGodot
    public String getInstalledVersionInfo() {
        Context ctx = getSafeContext();
        if (ctx == null) {
            return "{\"versionName\":\"1.0.0\",\"versionCode\":1}";
        }
        return UpdaterBridge.getInstalledVersionInfoJson(ctx);
    }

    @UsedByGodot
    public boolean canRequestPackageInstalls() {
        Context ctx = getSafeContext();
        return ctx != null && UpdaterBridge.canRequestPackageInstalls(ctx);
    }

    @UsedByGodot
    public void openInstallPermissionSettings() {
        Context ctx = getSafeContext();
        if (ctx != null) {
            UpdaterBridge.openInstallPermissionSettings(ctx, getActivity());
        }
    }

    @UsedByGodot
    public boolean hasNotificationPermission() {
        if (Build.VERSION.SDK_INT < 33) {
            return true;
        }
        Context ctx = getSafeContext();
        if (ctx == null) {
            return false;
        }
        return ctx.checkSelfPermission(POST_NOTIFICATIONS_PERM) == PackageManager.PERMISSION_GRANTED;
    }

    @UsedByGodot
    public void requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < 33) {
            return;
        }
        final Activity act = getActivity();
        if (act == null) {
            return;
        }
        if (act.checkSelfPermission(POST_NOTIFICATIONS_PERM) == PackageManager.PERMISSION_GRANTED) {
            return;
        }
        act.runOnUiThread(new Runnable() {
            @Override
            public void run() {
                try {
                    act.requestPermissions(new String[]{POST_NOTIFICATIONS_PERM}, REQ_CODE_NOTIFICATIONS);
                } catch (Throwable t) {
                    Log.w(TAG, "Gagal meminta kebenaran notifikasi: " + t.getMessage());
                }
            }
        });
    }

    @UsedByGodot
    public boolean startApkUpdate(String url, String fileName, String expectedSizeStr, String targetVersionCodeStr, String expectedSha256) {
        Context ctx = getSafeContext();
        if (ctx == null) {
            return false;
        }
        if (!UpdaterBridge.isAllowedHttpsUrl(url)) {
            UpdaterBridge.emitSimple(ctx, "error", "Pautan APK tidak sah atau tidak selamat.");
            return false;
        }

        String normSha = UpdaterBridge.normalizeSha256(expectedSha256);
        if (!normSha.isEmpty() && !UpdaterBridge.isValidSha256Hex(normSha)) {
            UpdaterBridge.emitSimple(ctx, "error", "Format hash SHA-256 tidak sah.");
            return false;
        }

        if (Build.VERSION.SDK_INT >= 33 && !hasNotificationPermission()) {
            requestNotificationPermission();
        }

        long expectedSize = 0L;
        long targetVerCode = 0L;
        try {
            if (expectedSizeStr != null && !expectedSizeStr.trim().isEmpty()) {
                expectedSize = Long.parseLong(expectedSizeStr.trim());
            }
        } catch (Throwable ignored) {
        }
        try {
            if (targetVersionCodeStr != null && !targetVersionCodeStr.trim().isEmpty()) {
                targetVerCode = Long.parseLong(targetVersionCodeStr.trim());
            }
        } catch (Throwable ignored) {
        }

        // Reuse cached verified APK only when version code, size, header AND SHA-256 match
        File existingPending = UpdaterBridge.getPendingApkFile(ctx);
        long savedCode = UpdaterBridge.prefs(ctx).getLong(UpdaterBridge.KEY_PENDING_APK_CODE, 0L);
        if (existingPending != null && targetVerCode > 0L && savedCode == targetVerCode) {
            if (UpdaterBridge.isValidApkFile(existingPending, expectedSize) && UpdaterBridge.verifyFileSha256(existingPending, normSha)) {
                UpdaterBridge.emitStatusWithSha(ctx, "completed", "APK sedia ada disahkan! Membuka pemasang...", !normSha.isEmpty());
                UpdaterBridge.launchInstallerSafely(ctx, existingPending, true);
                return true;
            }
            existingPending.delete();
            UpdaterBridge.clearPendingApk(ctx);
        }

        Intent svc = new Intent(ctx, ApkDownloadService.class);
        svc.setAction(ApkDownloadService.ACTION_START);
        svc.putExtra(ApkDownloadService.EXTRA_URL, url.trim());
        svc.putExtra(ApkDownloadService.EXTRA_FILE_NAME, UpdaterBridge.sanitizeApkFileName(fileName));
        svc.putExtra(ApkDownloadService.EXTRA_EXPECTED_SIZE, expectedSize);
        svc.putExtra(ApkDownloadService.EXTRA_TARGET_VERSION_CODE, targetVerCode);
        svc.putExtra(ApkDownloadService.EXTRA_EXPECTED_SHA256, normSha);

        try {
            if (Build.VERSION.SDK_INT >= 26) {
                ctx.startForegroundService(svc);
            } else {
                ctx.startService(svc);
            }
            return true;
        } catch (Throwable t) {
            Log.e(TAG, "Gagal memulakan ApkDownloadService: " + t.getMessage());
            UpdaterBridge.emitSimple(ctx, "error", "Gagal memulakan servis muat turun latar belakang: " + t.getMessage());
            return false;
        }
    }

    @UsedByGodot
    public void cancelApkUpdate() {
        Context ctx = getSafeContext();
        if (ctx == null) {
            return;
        }
        Intent svc = new Intent(ctx, ApkDownloadService.class);
        svc.setAction(ApkDownloadService.ACTION_CANCEL);
        try {
            ctx.startService(svc);
        } catch (Throwable t) {
            Log.w(TAG, "Gagal menghantar isyarat batal: " + t.getMessage());
            UpdaterBridge.setDownloading(false);
        }
    }

    @UsedByGodot
    public boolean triggerPendingInstall() {
        Context ctx = getSafeContext();
        if (ctx == null) {
            return false;
        }
        File apk = UpdaterBridge.getPendingApkFile(ctx);
        if (apk == null) {
            UpdaterBridge.emitSimple(ctx, "error", "Tiada fail APK yang sedia untuk dipasang.");
            return false;
        }
        String savedSha = UpdaterBridge.prefs(ctx).getString(UpdaterBridge.KEY_PENDING_APK_SHA256, "");
        UpdaterBridge.verifyPendingApkAndLaunchAsync(ctx, apk, savedSha, true);
        return true;
    }

    @UsedByGodot
    public String getUpdaterState() {
        Context ctx = getSafeContext();
        return UpdaterBridge.getCurrentStateJson(ctx);
    }

    @UsedByGodot
    public void cleanOldApks() {
        Context ctx = getSafeContext();
        if (ctx != null) {
            UpdaterBridge.cleanOldApks(ctx);
        }
    }
}
