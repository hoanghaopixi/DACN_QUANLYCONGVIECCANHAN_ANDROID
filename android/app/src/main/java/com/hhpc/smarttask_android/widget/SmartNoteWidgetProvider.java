package com.hhpc.smarttask_android.widget;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.util.SizeF;
import android.view.View;
import android.widget.RemoteViews;

import com.hhpc.smarttask_android.MainActivity;
import com.hhpc.smarttask_android.R;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

public class SmartNoteWidgetProvider extends AppWidgetProvider {

    public static final String ACTION_NOTE_WIDGET_CLICK =
            "com.hhpc.smarttask_android.ACTION_NOTE_WIDGET_CLICK";
    public static final String ACTION_REFRESH_NOTE_WIDGETS =
            "com.hhpc.smarttask_android.ACTION_REFRESH_NOTE_WIDGETS";

    public static final String EXTRA_NOTE_ROUTE = "extra_note_route";

    public static void updateAllWidgets(Context context) {
        refreshAllWidgets(context);
    }

    public static void updateSingleWidget(
            Context context,
            AppWidgetManager manager,
            int appWidgetId
    ) {
        if (appWidgetId <= 0 || manager == null) return;
        SmartNoteWidgetData data = SmartNoteWidgetData.load(context);
        RemoteViews views = buildResponsiveRemoteViews(context, manager, appWidgetId, data);
        manager.updateAppWidget(appWidgetId, views);
    }

    public static RemoteViews buildPreviewRemoteViews(Context context) {
        // Pure static preview RemoteViews (no PendingIntents or setInt reflection)
        // so OEM launchers (Vivo OriginOS, MIUI, One UI) always inflate it reliably.
        RemoteViews views = new RemoteViews(context.getPackageName(), R.layout.widget_notes_preview);
        SmartNoteWidgetData data = SmartNoteWidgetData.load(context);
        SmartNoteWidgetData.NoteRow note = data.isLoggedIn ? data.getPrimaryNote() : null;
        if (note != null) {
            String prefix = note.isLocked ? "🔒 " : (note.isPinned ? "📌 " : "");
            String titleText = (note.title == null || note.title.trim().isEmpty())
                    ? (data.isEnglish ? "Untitled" : "Chưa có tiêu đề")
                    : note.title.trim();
            views.setTextViewText(R.id.note_preview_title, prefix + titleText);
            String bodyText = (note.body != null && !note.body.trim().isEmpty())
                    ? note.body.trim()
                    : (data.isEnglish ? "Tap to add note content..." : "Chạm để viết nội dung ghi chú...");
            views.setTextViewText(R.id.note_preview_body, bodyText);
        } else if (data.isEnglish) {
            views.setTextViewText(R.id.note_preview_title, "📌 Weekly plan");
            views.setTextViewText(
                    R.id.note_preview_body,
                    "• Finish project report\n• Prepare presentation slides\n• Verify Android UI"
            );
        }
        return views;
    }

    public static void refreshAllWidgets(Context context) {
        AppWidgetManager manager = AppWidgetManager.getInstance(context);
        ComponentName component = new ComponentName(context, SmartNoteWidgetProvider.class);
        int[] ids = manager.getAppWidgetIds(component);
        if (ids == null || ids.length == 0) return;

        SmartNoteWidgetData data = SmartNoteWidgetData.load(context);
        for (int appWidgetId : ids) {
            RemoteViews views = buildResponsiveRemoteViews(context, manager, appWidgetId, data);
            manager.updateAppWidget(appWidgetId, views);
        }
    }

    @Override
    public void onUpdate(Context context, AppWidgetManager appWidgetManager, int[] appWidgetIds) {
        if (appWidgetIds == null || appWidgetIds.length == 0) return;
        SmartNoteWidgetData data = SmartNoteWidgetData.load(context);
        for (int appWidgetId : appWidgetIds) {
            // Fallback for OEM launchers that pin widgets without invoking ConfigActivity:
            // if a note was explicitly selected in SmartTask moments ago, bind it immediately.
            if (data.isLoggedIn && SmartNoteWidgetData.getBoundNoteId(context, appWidgetId) <= 0) {
                int pendingId = SmartNoteWidgetData.consumeFreshPendingPinNoteId(context);
                if (pendingId > 0) {
                    SmartNoteWidgetData.NoteRow pendingNote = data.findNoteById(context, pendingId);
                    if (pendingNote != null) {
                        SmartNoteWidgetData.bindNoteToWidget(context, appWidgetId, pendingNote);
                    }
                }
            }
            RemoteViews views = buildResponsiveRemoteViews(context, appWidgetManager, appWidgetId, data);
            appWidgetManager.updateAppWidget(appWidgetId, views);
        }
    }

    @Override
    public void onDeleted(Context context, int[] appWidgetIds) {
        super.onDeleted(context, appWidgetIds);
        if (appWidgetIds == null) return;
        for (int appWidgetId : appWidgetIds) {
            SmartNoteWidgetData.removeBoundNoteId(context, appWidgetId);
        }
    }

    @Override
    public void onAppWidgetOptionsChanged(
            Context context,
            AppWidgetManager appWidgetManager,
            int appWidgetId,
            Bundle newOptions
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions);
        SmartNoteWidgetData data = SmartNoteWidgetData.load(context);
        RemoteViews views = buildResponsiveRemoteViews(context, appWidgetManager, appWidgetId, data);
        appWidgetManager.updateAppWidget(appWidgetId, views);
    }

    @Override
    public void onReceive(Context context, Intent intent) {
        super.onReceive(context, intent);
        if (intent == null || intent.getAction() == null) return;

        String action = intent.getAction();
        if (ACTION_REFRESH_NOTE_WIDGETS.equals(action)
                || Intent.ACTION_DATE_CHANGED.equals(action)
                || Intent.ACTION_LOCALE_CHANGED.equals(action)
                || Intent.ACTION_CONFIGURATION_CHANGED.equals(action)) {
            refreshAllWidgets(context);
            return;
        }

        if (ACTION_NOTE_WIDGET_CLICK.equals(action)) {
            String route = intent.getStringExtra(EXTRA_NOTE_ROUTE);
            if (route == null || route.trim().isEmpty()) {
                route = "notes";
            }
            launchAppWithRoute(context, route);
        }
    }

    @SuppressWarnings({"deprecation", "unchecked"})
    private static List<SizeF> extractLauncherSizes(Bundle options) {
        if (options == null) return new ArrayList<>();
        ArrayList<SizeF> sizes = null;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            sizes = options.getParcelableArrayList(AppWidgetManager.OPTION_APPWIDGET_SIZES, SizeF.class);
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            sizes = options.getParcelableArrayList(AppWidgetManager.OPTION_APPWIDGET_SIZES);
        }
        return sizes != null ? sizes : new ArrayList<>();
    }

    private static RemoteViews buildResponsiveRemoteViews(
            Context context,
            AppWidgetManager manager,
            int appWidgetId,
            SmartNoteWidgetData data
    ) {
        Bundle options = (manager != null && appWidgetId > 0)
                ? manager.getAppWidgetOptions(appWidgetId)
                : null;

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            List<SizeF> exactSizes = extractLauncherSizes(options);
            if (!exactSizes.isEmpty()) {
                Map<SizeF, RemoteViews> mapping = new HashMap<>();
                for (SizeF size : exactSizes) {
                    float w = Math.max(110f, size.getWidth());
                    float h = Math.max(110f, size.getHeight());
                    mapping.put(size, buildSingleSizeRemoteViews(context, appWidgetId, data, w, h));
                }
                return new RemoteViews(mapping);
            }
        }

        float estW = options != null ? options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 155) : 155;
        float estH = options != null ? options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 145) : 145;
        if (estW <= 0f) estW = 155f;
        if (estH <= 0f) estH = 145f;
        return buildSingleSizeRemoteViews(context, appWidgetId, data, estW, estH);
    }

    private static RemoteViews buildSingleSizeRemoteViews(
            Context context,
            int appWidgetId,
            SmartNoteWidgetData data,
            float widthDp,
            float heightDp
    ) {
        RemoteViews views = new RemoteViews(context.getPackageName(), R.layout.widget_notes);

        float fontScale = Math.max(1.0f, context.getResources().getConfiguration().fontScale);
        // Reserve outer safe inset (16dp) + inner padding (25dp) + header (28dp)
        // + divider/margins (16dp) + bottom safety (15dp) = 100dp so text NEVER overflows card bounds.
        float usableBodyHeightDp = Math.max(18f, heightDp - 100f);
        float lineHeightDp = (12f * fontScale * 1.28f) + 2.5f;
        int maxLines = Math.max(1, Math.min(24, (int) Math.floor(usableBodyHeightDp / lineHeightDp)));

        PendingIntent changeNotePi = buildConfigPendingIntent(context, appWidgetId);
        views.setOnClickPendingIntent(R.id.btn_note_change, changeNotePi);

        SmartNoteWidgetData.NoteRow note = data.resolveNoteForWidget(context, appWidgetId);

        if (!data.isLoggedIn) {
            String fallbackHeader = data.isEnglish ? "Quick Note" : "Ghi chú";
            views.setTextViewText(R.id.note_header_title, fallbackHeader);
            views.setViewVisibility(R.id.note_updated_label, View.GONE);
            views.setViewVisibility(R.id.note_body_container, View.GONE);
            views.setViewVisibility(R.id.notes_empty_container, View.VISIBLE);
            views.setTextViewText(
                    R.id.notes_empty_text,
                    data.isEnglish
                            ? "Open SmartTask to sync note"
                            : "Mở SmartTask để đồng bộ ghi chú"
            );

            PendingIntent openNotesPi = buildClickIntent(context, "notes", appWidgetId * 100 + 1);
            views.setOnClickPendingIntent(R.id.note_widget_header, openNotesPi);
            views.setOnClickPendingIntent(R.id.notes_empty_container, openNotesPi);
            return views;
        }

        if (note == null) {
            String headerText = data.isEnglish ? "Select Note" : "Chọn ghi chú";
            views.setTextViewText(R.id.note_header_title, headerText);
            views.setViewVisibility(R.id.note_updated_label, View.GONE);
            views.setViewVisibility(R.id.note_body_container, View.GONE);
            views.setViewVisibility(R.id.notes_empty_container, View.VISIBLE);
            views.setTextViewText(
                    R.id.notes_empty_text,
                    data.isEnglish
                            ? "Tap to choose a note to display"
                            : "Chạm để chọn ghi chú hiển thị"
            );

            views.setOnClickPendingIntent(R.id.note_widget_header, changeNotePi);
            views.setOnClickPendingIntent(R.id.notes_empty_container, changeNotePi);
            return views;
        }

        views.setViewVisibility(R.id.note_body_container, View.VISIBLE);
        views.setViewVisibility(R.id.notes_empty_container, View.GONE);

        String prefix = note.isLocked ? "🔒 " : (note.isPinned ? "📌 " : "");
        String titleText = (note.title == null || note.title.trim().isEmpty())
                ? (data.isEnglish ? "Untitled" : "Chưa có tiêu đề")
                : note.title.trim();
        views.setTextViewText(R.id.note_header_title, prefix + titleText);

        boolean showDate = widthDp >= 210f
                && note.updatedLabel != null
                && !note.updatedLabel.trim().isEmpty();
        if (showDate) {
            views.setViewVisibility(R.id.note_updated_label, View.VISIBLE);
            views.setTextViewText(R.id.note_updated_label, note.updatedLabel.trim());
        } else {
            views.setViewVisibility(R.id.note_updated_label, View.GONE);
        }

        String bodyText = note.body != null ? note.body.trim() : "";
        if (bodyText.isEmpty()) {
            bodyText = data.isEnglish
                    ? "Tap to add note content..."
                    : "Chạm để viết nội dung ghi chú...";
        }
        views.setTextViewText(R.id.note_body_content, bodyText);
        views.setInt(R.id.note_body_content, "setMaxLines", maxLines);

        String route = note.id > 0 ? ("note:" + note.id) : "notes";
        PendingIntent openNotePi = buildClickIntent(context, route, appWidgetId * 100 + 10);
        views.setOnClickPendingIntent(R.id.note_widget_header, openNotePi);
        views.setOnClickPendingIntent(R.id.note_body_container, openNotePi);
        views.setOnClickPendingIntent(R.id.note_body_content, openNotePi);

        return views;
    }

    private static PendingIntent buildConfigPendingIntent(Context context, int appWidgetId) {
        Intent configIntent = new Intent(context, SmartNoteWidgetConfigActivity.class);
        configIntent.setAction(AppWidgetManager.ACTION_APPWIDGET_CONFIGURE);
        configIntent.putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId);
        configIntent.setData(Uri.parse("smarttask://note-widget/config/" + appWidgetId));
        configIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags |= PendingIntent.FLAG_IMMUTABLE;
        }
        return PendingIntent.getActivity(context, appWidgetId * 100 + 3, configIntent, flags);
    }

    private static PendingIntent buildClickIntent(Context context, String route, int requestCode) {
        Intent intent = new Intent(context, SmartNoteWidgetProvider.class);
        intent.setAction(ACTION_NOTE_WIDGET_CLICK);
        intent.putExtra(EXTRA_NOTE_ROUTE, route);
        intent.setData(Uri.parse("smarttask://note-widget/click/" + requestCode + "/" + route));
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags |= PendingIntent.FLAG_IMMUTABLE;
        }
        return PendingIntent.getBroadcast(context, requestCode, intent, flags);
    }

    private static void launchAppWithRoute(Context context, String route) {
        Intent launchIntent = new Intent(context, MainActivity.class);
        launchIntent.putExtra(MainActivity.EXTRA_WIDGET_ROUTE, route);
        launchIntent.addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK
                        | Intent.FLAG_ACTIVITY_CLEAR_TOP
                        | Intent.FLAG_ACTIVITY_SINGLE_TOP
        );
        context.startActivity(launchIntent);
    }
}
