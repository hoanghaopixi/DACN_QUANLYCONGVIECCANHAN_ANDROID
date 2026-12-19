package com.hhpc.smarttask_android;

import android.Manifest;
import android.app.Activity;
import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.content.ComponentName;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.speech.RecognizerIntent;
import android.util.Log;
import android.widget.RemoteViews;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;

import com.hhpc.smarttask_android.widget.SmartNoteWidgetData;
import com.hhpc.smarttask_android.widget.SmartNoteWidgetProvider;
import com.hhpc.smarttask_android.widget.SmartTaskWidgetData;
import com.hhpc.smarttask_android.widget.SmartTaskWidgetProvider;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {

    public static final String CHANNEL_HOME_WIDGET = "com.hhpc.smarttask_android/home_widget";
    public static final String CHANNEL_VOICE_INPUT = "com.hhpc.smarttask_android/voice_input";
    public static final String EXTRA_WIDGET_ROUTE = "extra_widget_route";

    private static final int REQ_CODE_VOICE_DIALOG = 4401;
    private static final int REQ_CODE_RECORD_AUDIO = 4402;

    // Non-STT stub services that register android.speech.RecognitionService on some phones
    // (causing SpeechRecognizer.isRecognitionAvailable to return true falsely).
    private static final Set<String> NON_STT_PACKAGES = new HashSet<>(Arrays.asList(
            "com.anthropic.claude",
            "com.facebook.aura"
    ));

    @Nullable
    private MethodChannel widgetChannel;

    @Nullable
    private String pendingWidgetRoute;

    @Nullable
    private MethodChannel.Result pendingVoiceDialogResult;

    @Nullable
    private MethodChannel.Result pendingAudioPermissionResult;

    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    private volatile boolean activityFocusLostDuringPin = false;

    private static final Set<String> ALLOWED_WIDGET_ROUTES = new HashSet<>(Arrays.asList(
            "tasks",
            "calendar",
            "notes",
            "add_note",
            "add_task",
            "analytics"
    ));

    private static boolean isValidWidgetRoute(@Nullable String route) {
        if (route == null) return false;
        String trimmed = route.trim();
        if (ALLOWED_WIDGET_ROUTES.contains(trimmed)) {
            return true;
        }
        if (trimmed.startsWith("note:") && trimmed.length() > 5 && trimmed.length() <= 20) {
            try {
                return Integer.parseInt(trimmed.substring(5)) > 0;
            } catch (NumberFormatException ignored) {
                return false;
            }
        }
        return false;
    }

    @Override
    protected void onCreate(@Nullable Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        captureWidgetRoute(getIntent(), false);
    }

    @Override
    protected void onDestroy() {
        mainHandler.removeCallbacksAndMessages(null);
        pendingVoiceDialogResult = null;
        pendingAudioPermissionResult = null;
        super.onDestroy();
    }

    @Override
    protected void onPause() {
        activityFocusLostDuringPin = true;
        super.onPause();
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (!hasFocus) {
            activityFocusLostDuringPin = true;
        }
    }

    @Override
    protected void onNewIntent(@NonNull Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        captureWidgetRoute(intent, true);
    }

    private void captureWidgetRoute(@Nullable Intent intent, boolean notifyIfReady) {
        if (intent == null) return;
        String route = intent.getStringExtra(EXTRA_WIDGET_ROUTE);
        if (route == null || route.trim().isEmpty()) return;
        intent.removeExtra(EXTRA_WIDGET_ROUTE);

        String normalizedRoute = route.trim();
        if (!isValidWidgetRoute(normalizedRoute)) {
            Log.w("SmartTaskWidget", "Ignored invalid external widget route");
            return;
        }

        if (notifyIfReady && widgetChannel != null) {
            widgetChannel.invokeMethod("onWidgetRoute", normalizedRoute);
        } else {
            pendingWidgetRoute = normalizedRoute;
        }
    }

    private void requestPinWidgetInternal(
            @NonNull ComponentName provider,
            @Nullable RemoteViews preview,
            @NonNull Class<?> receiverClass,
            @NonNull String callbackAction,
            int requestCode,
            @NonNull MethodChannel.Result result,
            boolean detailed
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            result.success(detailed ? "unsupported" : false);
            return;
        }
        AppWidgetManager manager = AppWidgetManager.getInstance(this);
        if (!manager.isRequestPinAppWidgetSupported()) {
            Log.d("SmartTaskWidget", "isRequestPinAppWidgetSupported=false on " + Build.MANUFACTURER);
            result.success(detailed ? "unsupported" : false);
            return;
        }

        activityFocusLostDuringPin = false;
        boolean requested = false;
        try {
            Bundle extras = null;
            if (preview != null) {
                extras = new Bundle();
                extras.putParcelable(AppWidgetManager.EXTRA_APPWIDGET_PREVIEW, preview);
            }
            Intent callbackIntent = new Intent(this, receiverClass);
            callbackIntent.setAction(callbackAction);
            int piFlags = PendingIntent.FLAG_UPDATE_CURRENT;
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                piFlags |= PendingIntent.FLAG_MUTABLE;
            }
            PendingIntent successCallback = PendingIntent.getBroadcast(
                    this,
                    requestCode,
                    callbackIntent,
                    piFlags
            );
            requested = manager.requestPinAppWidget(provider, extras, successCallback);
            Log.d("SmartTaskWidget", "requestPinAppWidget(" + provider.getShortClassName()
                    + ") with preview -> " + requested + " (" + Build.MANUFACTURER + ")");
        } catch (Exception e) {
            Log.w("SmartTaskWidget", "requestPinAppWidget with preview failed: " + e.getMessage());
        }

        if (!requested) {
            try {
                requested = manager.requestPinAppWidget(provider, null, null);
                Log.d("SmartTaskWidget", "requestPinAppWidget(" + provider.getShortClassName()
                        + ") fallback null extras -> " + requested);
            } catch (Exception e) {
                Log.w("SmartTaskWidget", "requestPinAppWidget fallback failed: " + e.getMessage());
                requested = false;
            }
        }

        if (!requested) {
            result.success(detailed ? "unsupported" : false);
            return;
        }

        if (!detailed) {
            result.success(true);
            return;
        }

        mainHandler.postDelayed(() -> {
            if (isFinishing() || isDestroyed()) {
                return;
            }
            if (activityFocusLostDuringPin || !hasWindowFocus()) {
                result.success("shown");
                return;
            }
            // Some OEM launchers (Vivo OriginOS, MIUI) silently drop requests containing
            // EXTRA_APPWIDGET_PREVIEW or PendingIntent. Retry once with minimal null params.
            boolean retried = false;
            try {
                retried = manager.requestPinAppWidget(provider, null, null);
                Log.d("SmartTaskWidget", "Silent-drop retry without preview -> " + retried);
            } catch (Exception ignored) {
            }
            if (!retried) {
                result.success("blocked_oem");
                return;
            }
            mainHandler.postDelayed(() -> {
                if (isFinishing() || isDestroyed()) {
                    return;
                }
                if (activityFocusLostDuringPin || !hasWindowFocus()) {
                    result.success("shown");
                } else {
                    result.success("blocked_oem");
                }
            }, 500);
        }, 650);
    }

    private Map<String, Object> inspectVoiceCapabilities() {
        PackageManager pm = getPackageManager();
        boolean hasPermission = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED;

        List<ResolveInfo> services = pm.queryIntentServices(
                new Intent("android.speech.RecognitionService"),
                0
        );
        List<String> realServicePackages = new ArrayList<>();
        if (services != null) {
            for (ResolveInfo info : services) {
                if (info.serviceInfo != null && info.serviceInfo.packageName != null) {
                    String pkg = info.serviceInfo.packageName;
                    if (!NON_STT_PACKAGES.contains(pkg)) {
                        realServicePackages.add(pkg);
                    }
                }
            }
        }

        Intent dialogIntent = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
        List<ResolveInfo> activities = pm.queryIntentActivities(dialogIntent, 0);
        List<String> validDialogPackages = new ArrayList<>();
        String googleDialogPackage = null;
        if (activities != null) {
            for (ResolveInfo info : activities) {
                if (info.activityInfo != null && info.activityInfo.packageName != null) {
                    String pkg = info.activityInfo.packageName;
                    if (!NON_STT_PACKAGES.contains(pkg)) {
                        validDialogPackages.add(pkg);
                        if ("com.google.android.tts".equals(pkg)) {
                            googleDialogPackage = pkg;
                        } else if (googleDialogPackage == null
                                && "com.google.android.googlequicksearchbox".equals(pkg)) {
                            googleDialogPackage = pkg;
                        }
                    }
                }
            }
        }
        boolean hasDialogActivity = !validDialogPackages.isEmpty();

        boolean hasPlayStore = false;
        try {
            pm.getPackageInfo("com.android.vending", 0);
            hasPlayStore = true;
        } catch (PackageManager.NameNotFoundException ignored) {
        }

        Map<String, Object> map = new HashMap<>();
        map.put("hasPermission", hasPermission);
        map.put("hasRealService", !realServicePackages.isEmpty());
        map.put("hasDialogActivity", hasDialogActivity);
        map.put("googleDialogPackage", googleDialogPackage);
        map.put("hasPlayStore", hasPlayStore);
        map.put("services", realServicePackages);
        return map;
    }

    private void startSystemVoiceDialog(
            @Nullable String locale,
            @Nullable String prompt,
            @NonNull MethodChannel.Result result
    ) {
        if (pendingVoiceDialogResult != null) {
            pendingVoiceDialogResult.success(null);
            pendingVoiceDialogResult = null;
        }
        Intent intent = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
        intent.putExtra(
                RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                RecognizerIntent.LANGUAGE_MODEL_FREE_FORM
        );
        String targetLocale = (locale != null && !locale.trim().isEmpty()) ? locale : "vi-VN";
        intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE, targetLocale);
        intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, targetLocale);
        intent.putExtra(RecognizerIntent.EXTRA_ONLY_RETURN_LANGUAGE_PREFERENCE, false);
        intent.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3);
        if (prompt != null && !prompt.trim().isEmpty()) {
            intent.putExtra(RecognizerIntent.EXTRA_PROMPT, prompt);
        }

        // Prefer Google's voice input activity when installed
        PackageManager pm = getPackageManager();
        List<ResolveInfo> activities = pm.queryIntentActivities(intent, 0);
        String preferredGooglePkg = null;
        if (activities != null) {
            for (ResolveInfo info : activities) {
                if (info.activityInfo != null && info.activityInfo.packageName != null) {
                    String pkg = info.activityInfo.packageName;
                    if ("com.google.android.tts".equals(pkg)) {
                        preferredGooglePkg = pkg;
                        break;
                    } else if ("com.google.android.googlequicksearchbox".equals(pkg)) {
                        preferredGooglePkg = pkg;
                    }
                }
            }
        }
        if (preferredGooglePkg != null) {
            intent.setPackage(preferredGooglePkg);
        }

        try {
            pendingVoiceDialogResult = result;
            startActivityForResult(intent, REQ_CODE_VOICE_DIALOG);
        } catch (Exception firstError) {
            if (preferredGooglePkg != null) {
                try {
                    intent.setPackage(null);
                    startActivityForResult(intent, REQ_CODE_VOICE_DIALOG);
                    return;
                } catch (Exception secondError) {
                    pendingVoiceDialogResult = null;
                    result.error("NO_VOICE_ACTIVITY", secondError.getMessage(), null);
                    return;
                }
            }
            pendingVoiceDialogResult = null;
            result.error("NO_VOICE_ACTIVITY", firstError.getMessage(), null);
        }
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, @Nullable Intent data) {
        if (requestCode == REQ_CODE_VOICE_DIALOG && pendingVoiceDialogResult != null) {
            MethodChannel.Result res = pendingVoiceDialogResult;
            pendingVoiceDialogResult = null;
            if (resultCode == Activity.RESULT_OK && data != null) {
                ArrayList<String> matches =
                        data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS);
                if (matches != null && !matches.isEmpty()) {
                    res.success(matches.get(0));
                    return;
                }
            }
            res.success(null);
            return;
        }
        super.onActivityResult(requestCode, resultCode, data);
    }

    @Override
    public void onRequestPermissionsResult(
            int requestCode,
            @NonNull String[] permissions,
            @NonNull int[] grantResults
    ) {
        if (requestCode == REQ_CODE_RECORD_AUDIO && pendingAudioPermissionResult != null) {
            MethodChannel.Result res = pendingAudioPermissionResult;
            pendingAudioPermissionResult = null;
            boolean granted = grantResults.length > 0
                    && grantResults[0] == PackageManager.PERMISSION_GRANTED;
            res.success(granted);
            return;
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
    }

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);

        widgetChannel = new MethodChannel(
                flutterEngine.getDartExecutor().getBinaryMessenger(),
                CHANNEL_HOME_WIDGET
        );

        widgetChannel.setMethodCallHandler((call, result) -> {
            switch (call.method) {
                case "updateWidgetData": {
                    String json = call.argument("json");
                    if (json == null) {
                        json = call.argument("snapshotJson");
                    }
                    if (json != null) {
                        SmartTaskWidgetData.saveSnapshotJson(getApplicationContext(), json);
                        SmartTaskWidgetProvider.updateAllWidgets(getApplicationContext());
                    }
                    result.success(true);
                    break;
                }
                case "clearWidgetData": {
                    SmartTaskWidgetData.clearSnapshot(getApplicationContext());
                    SmartTaskWidgetProvider.updateAllWidgets(getApplicationContext());
                    result.success(true);
                    break;
                }
                case "isPinWidgetSupported": {
                    boolean supported = false;
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        AppWidgetManager manager = AppWidgetManager.getInstance(getApplicationContext());
                        supported = manager.isRequestPinAppWidgetSupported();
                    }
                    result.success(supported);
                    break;
                }
                case "requestPinWidget": {
                    requestPinWidgetInternal(
                            new ComponentName(this, SmartTaskWidgetProvider.class),
                            new RemoteViews(getPackageName(), R.layout.widget_preview),
                            SmartTaskWidgetProvider.class,
                            AppWidgetManager.ACTION_APPWIDGET_UPDATE,
                            7101,
                            result,
                            false
                    );
                    break;
                }
                case "requestPinWidgetWithStatus": {
                    requestPinWidgetInternal(
                            new ComponentName(this, SmartTaskWidgetProvider.class),
                            new RemoteViews(getPackageName(), R.layout.widget_preview),
                            SmartTaskWidgetProvider.class,
                            AppWidgetManager.ACTION_APPWIDGET_UPDATE,
                            7101,
                            result,
                            true
                    );
                    break;
                }
                case "updateNoteWidgetData": {
                    String json = call.argument("json");
                    if (json != null) {
                        SmartNoteWidgetData.saveSnapshotJson(getApplicationContext(), json);
                        SmartNoteWidgetProvider.updateAllWidgets(getApplicationContext());
                    }
                    result.success(true);
                    break;
                }
                case "removeNoteFromWidgetCache": {
                    Integer noteId = call.argument("noteId");
                    if (noteId != null && noteId > 0) {
                        SmartNoteWidgetData.removeCachedNote(getApplicationContext(), noteId);
                        SmartNoteWidgetProvider.updateAllWidgets(getApplicationContext());
                    }
                    result.success(true);
                    break;
                }
                case "clearNoteWidgetData": {
                    SmartNoteWidgetData.clearSnapshot(getApplicationContext());
                    SmartNoteWidgetProvider.updateAllWidgets(getApplicationContext());
                    result.success(true);
                    break;
                }
                case "requestPinNoteWidget": {
                    Integer noteId = call.argument("noteId");
                    if (noteId != null && noteId > 0) {
                        SmartNoteWidgetData.setPendingPinNoteId(getApplicationContext(), noteId);
                    } else {
                        SmartNoteWidgetData.clearPendingPinNoteId(getApplicationContext());
                    }
                    requestPinWidgetInternal(
                            new ComponentName(this, SmartNoteWidgetProvider.class),
                            SmartNoteWidgetProvider.buildPreviewRemoteViews(this),
                            SmartNoteWidgetProvider.class,
                            SmartNoteWidgetProvider.ACTION_REFRESH_NOTE_WIDGETS,
                            7102,
                            result,
                            false
                    );
                    break;
                }
                case "requestPinNoteWidgetWithStatus": {
                    Integer noteId = call.argument("noteId");
                    if (noteId != null && noteId > 0) {
                        SmartNoteWidgetData.setPendingPinNoteId(getApplicationContext(), noteId);
                    } else {
                        SmartNoteWidgetData.clearPendingPinNoteId(getApplicationContext());
                    }
                    requestPinWidgetInternal(
                            new ComponentName(this, SmartNoteWidgetProvider.class),
                            SmartNoteWidgetProvider.buildPreviewRemoteViews(this),
                            SmartNoteWidgetProvider.class,
                            SmartNoteWidgetProvider.ACTION_REFRESH_NOTE_WIDGETS,
                            7102,
                            result,
                            true
                    );
                    break;
                }
                case "openAppDetailsSettings": {
                    try {
                        Intent intent = new Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", getPackageName(), null)
                        );
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                        startActivity(intent);
                        result.success(true);
                    } catch (Exception e) {
                        result.success(false);
                    }
                    break;
                }
                case "consumeInitialRoute":
                case "consumeInitialWidgetRoute": {
                    String route = pendingWidgetRoute;
                    pendingWidgetRoute = null;
                    result.success(route);
                    break;
                }
                default:
                    result.notImplemented();
                    break;
            }
        });

        MethodChannel voiceChannel = new MethodChannel(
                flutterEngine.getDartExecutor().getBinaryMessenger(),
                CHANNEL_VOICE_INPUT
        );

        voiceChannel.setMethodCallHandler((call, result) -> {
            switch (call.method) {
                case "checkVoiceCapabilities": {
                    result.success(inspectVoiceCapabilities());
                    break;
                }
                case "requestRecordAudioPermission": {
                    if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO)
                            == PackageManager.PERMISSION_GRANTED) {
                        result.success(true);
                    } else {
                        if (pendingAudioPermissionResult != null) {
                            pendingAudioPermissionResult.success(false);
                        }
                        pendingAudioPermissionResult = result;
                        ActivityCompat.requestPermissions(
                                this,
                                new String[]{Manifest.permission.RECORD_AUDIO},
                                REQ_CODE_RECORD_AUDIO
                        );
                    }
                    break;
                }
                case "startSystemVoiceDialog": {
                    String locale = call.argument("locale");
                    String prompt = call.argument("prompt");
                    startSystemVoiceDialog(locale, prompt, result);
                    break;
                }
                case "openGoogleSpeechPlayStore": {
                    try {
                        Intent market = new Intent(
                                Intent.ACTION_VIEW,
                                Uri.parse("market://details?id=com.google.android.tts")
                        );
                        market.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                        startActivity(market);
                        result.success(true);
                    } catch (Exception e) {
                        try {
                            Intent web = new Intent(
                                    Intent.ACTION_VIEW,
                                    Uri.parse("https://play.google.com/store/apps/details?id=com.google.android.tts")
                            );
                            web.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                            startActivity(web);
                            result.success(true);
                        } catch (Exception ex) {
                            result.success(false);
                        }
                    }
                    break;
                }
                case "openVoiceInputSettings": {
                    try {
                        Intent intent = new Intent(Settings.ACTION_VOICE_INPUT_SETTINGS);
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                        startActivity(intent);
                        result.success(true);
                    } catch (Exception e) {
                        try {
                            Intent fallback = new Intent(Settings.ACTION_SETTINGS);
                            fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                            startActivity(fallback);
                            result.success(true);
                        } catch (Exception ex) {
                            result.success(false);
                        }
                    }
                    break;
                }
                default:
                    result.notImplemented();
                    break;
            }
        });
    }
}
