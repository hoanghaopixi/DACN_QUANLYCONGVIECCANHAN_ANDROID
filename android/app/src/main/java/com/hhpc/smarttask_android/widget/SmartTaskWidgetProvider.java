package com.hhpc.smarttask_android.widget;

import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.os.Bundle;
import android.widget.RemoteViews;

import com.hhpc.smarttask_android.MainActivity;

public class SmartTaskWidgetProvider extends AppWidgetProvider {

    public static final String ACTION_WIDGET_CLICK =
            "com.hhpc.smarttask_android.ACTION_WIDGET_CLICK";
    public static final String ACTION_REFRESH_WIDGETS =
            "com.hhpc.smarttask_android.ACTION_REFRESH_WIDGETS";

    public static final String EXTRA_CLICK_ACTION = "extra_click_action";

    public static final String CLICK_OPEN_TASKS = "open_tasks";
    public static final String CLICK_OPEN_ADD_TASK = "open_add_task";
    public static final String CLICK_OPEN_ANALYTICS = "open_analytics";

    public static void updateAllWidgets(Context context) {
        refreshAllWidgets(context);
    }

    public static void refreshAllWidgets(Context context) {
        AppWidgetManager manager = AppWidgetManager.getInstance(context);
        ComponentName component = new ComponentName(context, SmartTaskWidgetProvider.class);
        int[] ids = manager.getAppWidgetIds(component);
        if (ids == null || ids.length == 0) return;

        SmartTaskWidgetData data = SmartTaskWidgetData.load(context);
        for (int appWidgetId : ids) {
            RemoteViews views = SmartTaskWidgetRenderer.buildResponsiveRemoteViews(
                    context, manager, appWidgetId, data
            );
            manager.updateAppWidget(appWidgetId, views);
        }
    }

    @Override
    public void onUpdate(Context context, AppWidgetManager appWidgetManager, int[] appWidgetIds) {
        if (appWidgetIds == null || appWidgetIds.length == 0) return;
        SmartTaskWidgetData data = SmartTaskWidgetData.load(context);
        for (int appWidgetId : appWidgetIds) {
            RemoteViews views = SmartTaskWidgetRenderer.buildResponsiveRemoteViews(
                    context, appWidgetManager, appWidgetId, data
            );
            appWidgetManager.updateAppWidget(appWidgetId, views);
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
        SmartTaskWidgetData data = SmartTaskWidgetData.load(context);
        RemoteViews views = SmartTaskWidgetRenderer.buildResponsiveRemoteViews(
                context, appWidgetManager, appWidgetId, data
        );
        appWidgetManager.updateAppWidget(appWidgetId, views);
    }

    @Override
    public void onDeleted(Context context, int[] appWidgetIds) {
        super.onDeleted(context, appWidgetIds);
        if (appWidgetIds == null) return;
        for (int id : appWidgetIds) {
            SmartTaskWidgetData.removeLegacyPage(context, id);
        }
    }

    @Override
    public void onReceive(Context context, Intent intent) {
        super.onReceive(context, intent);
        if (intent == null || intent.getAction() == null) return;

        String action = intent.getAction();
        if (ACTION_REFRESH_WIDGETS.equals(action)
                || Intent.ACTION_DATE_CHANGED.equals(action)
                || Intent.ACTION_TIME_CHANGED.equals(action)
                || Intent.ACTION_TIMEZONE_CHANGED.equals(action)
                || Intent.ACTION_LOCALE_CHANGED.equals(action)
                || Intent.ACTION_CONFIGURATION_CHANGED.equals(action)) {
            refreshAllWidgets(context);
            return;
        }

        if (ACTION_WIDGET_CLICK.equals(action)) {
            String clickAction = intent.getStringExtra(EXTRA_CLICK_ACTION);
            if (clickAction == null) return;

            if (CLICK_OPEN_TASKS.equals(clickAction)) {
                launchAppWithRoute(context, "tasks");
            } else if (CLICK_OPEN_ADD_TASK.equals(clickAction)) {
                launchAppWithRoute(context, "add_task");
            } else if (CLICK_OPEN_ANALYTICS.equals(clickAction)) {
                launchAppWithRoute(context, "analytics");
            }
        }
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
