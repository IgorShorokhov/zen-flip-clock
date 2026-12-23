package io.zenflip.app;

import android.app.Activity;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageInstaller;
import android.net.Uri;
import android.os.BatteryManager;
import android.os.Build;
import android.provider.Settings;
import android.view.DisplayCutout;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;

import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.io.OutputStream;

public final class Device {
    private static final String ACTION_STATUS = "io.zenflip.app.INSTALL_STATUS";
    private static final String[][] ROLES = {
        {"primary", "system_primary_dark", "system_accent1_200"},
        {"onPrimary", "system_on_primary_dark", "system_accent1_800"},
        {"primaryContainer", "system_primary_container_dark", "system_accent1_700"},
        {"onPrimaryContainer", "system_on_primary_container_dark", "system_accent1_100"},
        {"secondaryContainer", "system_secondary_container_dark", "system_accent2_700"},
        {"onSecondaryContainer", "system_on_secondary_container_dark", "system_accent2_100"},
        {"tertiary", "system_tertiary_dark", "system_accent3_200"},
        {"tertiaryContainer", "system_tertiary_container_dark", "system_accent3_700"},
        {"onTertiaryContainer", "system_on_tertiary_container_dark", "system_accent3_100"},
        {"onSurface", "system_on_surface_dark", "system_neutral1_100"},
        {"onSurfaceVariant", "system_on_surface_variant_dark", "system_neutral2_200"},
        {"outline", "system_outline_dark", "system_neutral2_400"},
        {"outlineVariant", "system_outline_variant_dark", "system_neutral2_700"},
        {"surfaceContainerLow", "system_surface_container_low_dark", "system_neutral1_900"},
        {"surfaceContainer", "system_surface_container_dark", "system_neutral1_900"},
        {"surfaceContainerHigh", "system_surface_container_high_dark", "system_neutral1_800"},
        {"surfaceContainerHighest", "system_surface_container_highest_dark", "system_neutral1_800"},
        {"inverseSurface", "system_neutral1_100", "system_neutral1_100"},
        {"inverseOnSurface", "system_neutral1_800", "system_neutral1_800"},
        {"inversePrimary", "system_accent1_600", "system_accent1_600"},
    };

    private static BroadcastReceiver receiver;

    private Device() {}

    public static native void installStatus(int status, String message);

    public static int battery(Context context) {
        Intent state = context.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        if (state == null) {
            return -1;
        }
        int level = state.getIntExtra(BatteryManager.EXTRA_LEVEL, -1);
        int scale = state.getIntExtra(BatteryManager.EXTRA_SCALE, 100);
        if (level < 0 || scale <= 0) {
            return -1;
        }
        int percent = Math.min(100, level * 100 / scale);
        return state.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0 ? percent + 1000 : percent;
    }

    public static String palette(Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return "";
        }
        int column = Build.VERSION.SDK_INT >= 34 ? 1 : 2;
        StringBuilder out = new StringBuilder();
        for (String[] role : ROLES) {
            int id = context.getResources().getIdentifier(role[column], "color", "android");
            if (id == 0) {
                return "";
            }
            out.append(role[0]).append('=')
               .append(String.format("#%06X", context.getColor(id) & 0xFFFFFF)).append(';');
        }
        return out.toString();
    }

    public static void useWholeScreen(Activity activity) {
        activity.runOnUiThread(() -> {
            Window window = activity.getWindow();
            window.getDecorView().getViewTreeObserver().addOnWindowFocusChangeListener(focused -> {
                if (focused) {
                    fillScreen(window);
                }
            });
            fillScreen(window);
        });
    }

    private static void fillScreen(Window window) {
        boolean modern = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R;
        WindowManager.LayoutParams params = window.getAttributes();
        params.layoutInDisplayCutoutMode = modern
            ? WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
            : WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
        window.setAttributes(params);
        if (modern) {
            window.setDecorFitsSystemWindows(false);
            WindowInsetsController bars = window.getInsetsController();
            if (bars != null) {
                bars.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
                bars.hide(WindowInsets.Type.systemBars());
            }
        }
    }

    public static int[] safeInsets(Activity activity) {
        int[] out = {0, 0, 0, 0, 0, 0};
        WindowInsets insets = activity.getWindow().getDecorView().getRootWindowInsets();
        if (insets == null) {
            return out;
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            out[4] = insets.getInsetsIgnoringVisibility(WindowInsets.Type.navigationBars()).bottom;
            out[5] = insets.getInsets(WindowInsets.Type.ime()).bottom;
        } else {
            out[4] = insets.getStableInsetBottom();
        }
        DisplayCutout cutout = insets.getDisplayCutout();
        if (cutout != null) {
            out[0] = cutout.getSafeInsetLeft();
            out[1] = cutout.getSafeInsetTop();
            out[2] = cutout.getSafeInsetRight();
            out[3] = cutout.getSafeInsetBottom();
        }
        return out;
    }

    public static boolean mayInstall(Context context) {
        return context.getPackageManager().canRequestPackageInstalls();
    }

    public static void askInstallPermission(Activity activity) {
        activity.startActivity(new Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:" + activity.getPackageName())));
    }

    public static String install(Activity activity, String path) {
        listen(activity);
        PackageInstaller installer = activity.getPackageManager().getPackageInstaller();
        PackageInstaller.SessionParams params =
            new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
        params.setAppPackageName(activity.getPackageName());
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED);
        }
        File file = new File(path);
        try {
            int id = installer.createSession(params);
            try (PackageInstaller.Session session = installer.openSession(id)) {
                try (InputStream in = new FileInputStream(file);
                     OutputStream out = session.openWrite("base.apk", 0, file.length())) {
                    byte[] buffer = new byte[1 << 16];
                    int count;
                    while ((count = in.read(buffer)) > 0) {
                        out.write(buffer, 0, count);
                    }
                    session.fsync(out);
                }
                Intent intent = new Intent(ACTION_STATUS).setPackage(activity.getPackageName());
                int flags = PendingIntent.FLAG_UPDATE_CURRENT
                    | (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S ? PendingIntent.FLAG_MUTABLE : 0);
                session.commit(PendingIntent.getBroadcast(activity, id, intent, flags).getIntentSender());
            }
            return "";
        } catch (Exception e) {
            return String.valueOf(e.getMessage());
        }
    }

    private static synchronized void listen(Activity activity) {
        if (receiver != null) {
            return;
        }
        receiver = new BroadcastReceiver() {
            @Override
            public void onReceive(Context context, Intent intent) {
                int status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
                if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                    Intent confirm = intent.getParcelableExtra(Intent.EXTRA_INTENT);
                    if (confirm != null) {
                        activity.startActivity(confirm);
                    }
                }
                installStatus(status, String.valueOf(intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)));
            }
        };
        IntentFilter filter = new IntentFilter(ACTION_STATUS);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            activity.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED);
        } else {
            activity.registerReceiver(receiver, filter);
        }
    }
}
