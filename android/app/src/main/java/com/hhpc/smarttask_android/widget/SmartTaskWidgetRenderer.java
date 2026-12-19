package com.hhpc.smarttask_android.widget;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.content.Context;
import android.content.Intent;
import android.content.res.ColorStateList;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.Paint;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.util.SizeF;
import android.util.TypedValue;
import android.view.View;
import android.widget.RemoteViews;

import com.hhpc.smarttask_android.R;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

public final class SmartTaskWidgetRenderer {

    private enum SizeTier {
        COMPACT, // 2x2
        WIDE,    // 3x2, 4x2, 5x2
        TALL,    // 2x3, 2x4+
        LARGE    // 3x3, 4x3, 4x4+
    }

    private static final int[] TASK_ROW_IDS = {
            R.id.task_row_1, R.id.task_row_2, R.id.task_row_3, R.id.task_row_4,
            R.id.task_row_5, R.id.task_row_6, R.id.task_row_7, R.id.task_row_8
    };
    private static final int[] TASK_TIME_IDS = {
            R.id.task_time_1, R.id.task_time_2, R.id.task_time_3, R.id.task_time_4,
            R.id.task_time_5, R.id.task_time_6, R.id.task_time_7, R.id.task_time_8
    };
    private static final int[] TASK_TITLE_IDS = {
            R.id.task_title_1, R.id.task_title_2, R.id.task_title_3, R.id.task_title_4,
            R.id.task_title_5, R.id.task_title_6, R.id.task_title_7, R.id.task_title_8
    };
    private static final int[] TASK_DONE_ICON_IDS = {
            R.id.task_done_icon_1, R.id.task_done_icon_2, R.id.task_done_icon_3, R.id.task_done_icon_4,
            R.id.task_done_icon_5, R.id.task_done_icon_6, R.id.task_done_icon_7, R.id.task_done_icon_8
    };

    private static final int[] TREND_BAR_IDS = {
            R.id.trend_bar_1, R.id.trend_bar_2, R.id.trend_bar_3, R.id.trend_bar_4,
            R.id.trend_bar_5, R.id.trend_bar_6, R.id.trend_bar_7
    };
    private static final int[] TREND_DAY_IDS = {
            R.id.trend_day_1, R.id.trend_day_2, R.id.trend_day_3, R.id.trend_day_4,
            R.id.trend_day_5, R.id.trend_day_6, R.id.trend_day_7
    };

    private SmartTaskWidgetRenderer() {}

    public static RemoteViews buildResponsiveRemoteViews(
            Context context,
            AppWidgetManager appWidgetManager,
            int appWidgetId,
            SmartTaskWidgetData data
    ) {
        Bundle options = appWidgetManager.getAppWidgetOptions(appWidgetId);

        // Primary path on Android 16+ (API 36+): RemoteCompose 2D flat sliding snap pager
        if (SmartTaskRemoteComposePager.isSupported()) {
            SizeF activeSize = resolveActiveSizeDp(context, options);
            RemoteViews rcPager = buildRemoteComposePagerForSize(
                    context,
                    appWidgetId,
                    data,
                    activeSize.getWidth(),
                    activeSize.getHeight()
            );
            if (rcPager != null) {
                return rcPager;
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            List<SizeF> exactSizes = extractLauncherSizes(options);
            Map<SizeF, RemoteViews> sizeMapping = new HashMap<>();

            if (!exactSizes.isEmpty()) {
                for (SizeF size : exactSizes) {
                    float w = Math.max(110f, size.getWidth());
                    float h = Math.max(110f, size.getHeight());
                    sizeMapping.put(size, buildCollectionListShellForSize(context, appWidgetId, data, w, h));
                }
                return new RemoteViews(sizeMapping);
            }

            float minW = options != null ? options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0) : 0;
            float maxW = options != null ? options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 0) : 0;
            float minH = options != null ? options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0) : 0;
            float maxH = options != null ? options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0) : 0;

            if (minW > 0 && maxH > 0) {
                SizeF portrait = new SizeF(minW, maxH);
                sizeMapping.put(portrait, buildCollectionListShellForSize(context, appWidgetId, data, minW, maxH));
                if (maxW > 0 && minH > 0 && (Math.abs(maxW - minW) > 8f || Math.abs(maxH - minH) > 8f)) {
                    SizeF landscape = new SizeF(maxW, minH);
                    sizeMapping.put(landscape, buildCollectionListShellForSize(context, appWidgetId, data, maxW, minH));
                }
                return new RemoteViews(sizeMapping);
            }

            sizeMapping.put(new SizeF(110f, 110f), buildCollectionListShellForSize(context, appWidgetId, data, 165f, 175f));
            sizeMapping.put(new SizeF(235f, 110f), buildCollectionListShellForSize(context, appWidgetId, data, 300f, 190f));
            sizeMapping.put(new SizeF(110f, 260f), buildCollectionListShellForSize(context, appWidgetId, data, 165f, 305f));
            sizeMapping.put(new SizeF(235f, 260f), buildCollectionListShellForSize(context, appWidgetId, data, 305f, 310f));
            return new RemoteViews(sizeMapping);
        }

        float estW = options != null ? options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 150) : 150;
        float estH = options != null ? options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 155) : 155;
        return buildLegacyShell(context, appWidgetId, data, estW, estH);
    }

    private static SizeF resolveActiveSizeDp(Context context, Bundle options) {
        boolean isLandscape = context.getResources().getConfiguration().orientation
                == Configuration.ORIENTATION_LANDSCAPE;

        List<SizeF> exactSizes = extractLauncherSizes(options);
        if (!exactSizes.isEmpty()) {
            SizeF chosen = exactSizes.get(0);
            for (SizeF candidate : exactSizes) {
                if (isLandscape) {
                    if (candidate.getWidth() > chosen.getWidth()) {
                        chosen = candidate;
                    }
                } else {
                    if (candidate.getHeight() >= chosen.getHeight()
                            && candidate.getWidth() <= chosen.getWidth() + 4f) {
                        chosen = candidate;
                    }
                }
            }
            return new SizeF(
                    Math.max(110f, chosen.getWidth()),
                    Math.max(110f, chosen.getHeight())
            );
        }

        float minW = options != null ? options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0) : 0;
        float maxW = options != null ? options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 0) : 0;
        float minH = options != null ? options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0) : 0;
        float maxH = options != null ? options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0) : 0;

        float w = isLandscape ? (maxW > 0 ? maxW : minW) : (minW > 0 ? minW : maxW);
        float h = isLandscape ? (minH > 0 ? minH : maxH) : (maxH > 0 ? maxH : minH);
        return new SizeF(
                w > 0 ? Math.max(110f, w) : 175f,
                h > 0 ? Math.max(110f, h) : 175f
        );
    }

    private static RemoteViews buildRemoteComposePagerForSize(
            Context context,
            int appWidgetId,
            SmartTaskWidgetData data,
            float widthDp,
            float heightDp
    ) {
        SizeTier tier = resolveTier(widthDp, heightDp);

        RemoteViews shellBgRv = new RemoteViews(context.getPackageName(), R.layout.widget_shell_bg);
        applyWatermarkSize(shellBgRv, tier);

        RemoteViews tasksPageRv = buildTasksPage(context, data, tier, widthDp, heightDp, false);
        RemoteViews reportPageRv = buildReportPage(context, data, tier, widthDp, heightDp, false);

        PendingIntent openTasksPi = createDirectPendingIntent(
                context, appWidgetId, SmartTaskWidgetProvider.CLICK_OPEN_TASKS, 1
        );
        PendingIntent openAddPi = createDirectPendingIntent(
                context, appWidgetId, SmartTaskWidgetProvider.CLICK_OPEN_ADD_TASK, 2
        );
        PendingIntent openAnalyticsPi = createDirectPendingIntent(
                context, appWidgetId, SmartTaskWidgetProvider.CLICK_OPEN_ANALYTICS, 3
        );

        return SmartTaskRemoteComposePager.tryBuildPagerRemoteViews(
                context,
                widthDp,
                heightDp,
                shellBgRv,
                tasksPageRv,
                reportPageRv,
                openTasksPi,
                openAddPi,
                openAnalyticsPi
        );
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

    private static SizeTier resolveTier(float widthDp, float heightDp) {
        boolean wide = widthDp >= 235f;
        boolean tall = heightDp >= 255f;
        if (wide && tall) return SizeTier.LARGE;
        if (wide) return SizeTier.WIDE;
        if (tall) return SizeTier.TALL;
        return SizeTier.COMPACT;
    }

    private static int getShellLayoutId(SizeTier tier) {
        switch (tier) {
            case WIDE: return R.layout.widget_shell_wide;
            case TALL: return R.layout.widget_shell_tall;
            case LARGE: return R.layout.widget_shell_large;
            default: return R.layout.widget_shell;
        }
    }

    private static RemoteViews buildCollectionListShellForSize(
            Context context,
            int appWidgetId,
            SmartTaskWidgetData data,
            float widthDp,
            float heightDp
    ) {
        SizeTier tier = resolveTier(widthDp, heightDp);
        RemoteViews shell = new RemoteViews(context.getPackageName(), getShellLayoutId(tier));
        applyWatermarkSize(shell, tier);

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            RemoteViews tasksPage = buildTasksPage(context, data, tier, widthDp, heightDp, true);
            RemoteViews reportPage = buildReportPage(context, data, tier, widthDp, heightDp, true);

            long tierSalt = (long) tier.ordinal() * 1000L;
            RemoteViews.RemoteCollectionItems items = new RemoteViews.RemoteCollectionItems.Builder()
                    .addItem(tierSalt + 100L, tasksPage)
                    .addItem(tierSalt + 200L, reportPage)
                    .setHasStableIds(true)
                    .setViewTypeCount(8)
                    .build();

            shell.setRemoteAdapter(R.id.widget_pages_list, items);
            shell.setPendingIntentTemplate(
                    R.id.widget_pages_list,
                    createCollectionTemplatePendingIntent(context, appWidgetId)
            );
        }
        return shell;
    }

    private static RemoteViews buildLegacyShell(
            Context context,
            int appWidgetId,
            SmartTaskWidgetData data,
            float widthDp,
            float heightDp
    ) {
        SizeTier tier = resolveTier(widthDp, heightDp);
        RemoteViews shell = new RemoteViews(context.getPackageName(), R.layout.widget_shell_legacy);
        applyWatermarkSize(shell, tier);
        shell.removeAllViews(R.id.widget_legacy_flipper);

        RemoteViews tasksPage = buildTasksPage(context, data, tier, widthDp, heightDp, false);
        RemoteViews reportPage = buildReportPage(context, data, tier, widthDp, heightDp, false);

        bindDirectLegacyIntents(context, appWidgetId, tasksPage, reportPage);

        shell.addView(R.id.widget_legacy_flipper, tasksPage);
        shell.addView(R.id.widget_legacy_flipper, reportPage);
        int activePage = SmartTaskWidgetData.getLegacyPage(context, appWidgetId);
        shell.setDisplayedChild(R.id.widget_legacy_flipper, activePage == 1 ? 1 : 0);
        return shell;
    }

    private static float getWatermarkSizeDp(SizeTier tier) {
        switch (tier) {
            case LARGE: return 78f;
            case WIDE: return 64f;
            case TALL: return 64f;
            default: return 54f;
        }
    }

    private static int getTasksLayoutId(SizeTier tier) {
        switch (tier) {
            case WIDE: return R.layout.widget_page_tasks_wide;
            case TALL: return R.layout.widget_page_tasks_tall;
            case LARGE: return R.layout.widget_page_tasks_large;
            default: return R.layout.widget_page_tasks_compact;
        }
    }

    private static int getReportLayoutId(SizeTier tier) {
        switch (tier) {
            case WIDE: return R.layout.widget_page_report_wide;
            case TALL: return R.layout.widget_page_report_tall;
            case LARGE: return R.layout.widget_page_report_large;
            default: return R.layout.widget_page_report_compact;
        }
    }

    private static int getLayoutMaxRowSlots(SizeTier tier) {
        switch (tier) {
            case WIDE: return 5;
            case TALL: return 6;
            case LARGE: return 8;
            default: return 4;
        }
    }

    private static int getVisibleRowBudget(Context context, SizeTier tier, float heightDp, int totalTasks) {
        // Reserve outer safe inset (16dp) + border/safety (6dp) + font scaling so rows never clip or protrude
        float fontScale = Math.max(1.0f, context.getResources().getConfiguration().fontScale);
        float safeHeightDp = Math.max(88f, heightDp - 22f);
        float chromeDp;
        float rowHeightDp;
        switch (tier) {
            case WIDE:
                chromeDp = 74f;
                rowHeightDp = 26f * fontScale;
                break;
            case TALL:
                chromeDp = 160f;
                rowHeightDp = 24.5f * fontScale;
                break;
            case LARGE:
                chromeDp = 140f;
                rowHeightDp = 27.5f * fontScale;
                break;
            default: // COMPACT
                chromeDp = 68f;
                rowHeightDp = 23.5f * fontScale;
                break;
        }

        int layoutSlots = getLayoutMaxRowSlots(tier);
        int capacity = Math.min(layoutSlots, Math.max(1, (int) Math.floor((safeHeightDp - chromeDp) / rowHeightDp)));

        // If tasks overflow and "+N more" footer will be displayed, reserve 19dp for the footer.
        if (totalTasks > capacity) {
            int capacityWithFooter = Math.min(
                    layoutSlots,
                    Math.max(1, (int) Math.floor((safeHeightDp - chromeDp - 19f) / rowHeightDp))
            );
            capacity = Math.min(capacity, capacityWithFooter);
        }
        return capacity;
    }

    private static void applyWatermarkSize(RemoteViews rv, SizeTier tier) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            float wmSize = getWatermarkSizeDp(tier);
            rv.setViewLayoutWidth(R.id.widget_watermark_logo, wmSize, TypedValue.COMPLEX_UNIT_DIP);
            rv.setViewLayoutHeight(R.id.widget_watermark_logo, wmSize, TypedValue.COMPLEX_UNIT_DIP);
        }
    }

    private static void applyPageViewportSize(
            RemoteViews rv,
            float heightDp,
            boolean useFillInIntents
    ) {
        if (useFillInIntents && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Account for outer 16dp vertical inset + border/safety so ListView item stays strictly inside card
            float innerHeightDp = Math.max(90f, heightDp - 20f);
            rv.setViewLayoutHeight(R.id.page_root, innerHeightDp, TypedValue.COMPLEX_UNIT_DIP);
        }
    }

    private static RemoteViews buildTasksPage(
            Context context,
            SmartTaskWidgetData data,
            SizeTier tier,
            float widthDp,
            float heightDp,
            boolean useFillInIntents
    ) {
        RemoteViews rv = new RemoteViews(context.getPackageName(), getTasksLayoutId(tier));
        applyPageViewportSize(rv, heightDp, useFillInIntents);
        boolean en = data.isEnglish;

        if (tier == SizeTier.COMPACT || tier == SizeTier.TALL) {
            rv.setTextViewText(R.id.tasks_header_title, en ? "TODAY" : "HÔM NAY");
        } else {
            rv.setTextViewText(R.id.tasks_header_title, en ? "TODAY'S TASKS" : "CÔNG VIỆC HÔM NAY");
        }

        if (tier == SizeTier.TALL) {
            rv.setTextViewText(R.id.txt_quick_add, en ? "Add task" : "Thêm việc");
        }

        if (tier == SizeTier.TALL || tier == SizeTier.LARGE) {
            rv.setTextViewText(R.id.tasks_date_subtitle, data.dateLabel);
        }

        boolean ready = data.hasSnapshot && data.isLoggedIn;
        int pct = (ready && data.todayTotal > 0)
                ? Math.round((data.todayCompleted * 100f) / data.todayTotal)
                : 0;

        if (!data.hasSnapshot) {
            rv.setTextViewText(
                    R.id.tasks_hero_count,
                    tier == SizeTier.COMPACT ? "--" : (en ? "Syncing" : "Chưa đồng bộ")
            );
            if (tier == SizeTier.TALL || tier == SizeTier.LARGE) {
                rv.setTextViewText(R.id.tasks_sub_badge, "SmartTask");
                rv.setProgressBar(R.id.tasks_progress_bar, 100, 0, false);
            }
        } else if (!data.isLoggedIn) {
            rv.setTextViewText(
                    R.id.tasks_hero_count,
                    tier == SizeTier.COMPACT ? "--" : (en ? "Sign in" : "Đăng nhập")
            );
            if (tier == SizeTier.TALL || tier == SizeTier.LARGE) {
                rv.setTextViewText(R.id.tasks_sub_badge, "SmartTask");
                rv.setProgressBar(R.id.tasks_progress_bar, 100, 0, false);
            }
        } else if (tier == SizeTier.COMPACT || tier == SizeTier.WIDE) {
            rv.setTextViewText(R.id.tasks_hero_count, data.todayCompleted + "/" + data.todayTotal);
        } else if (tier == SizeTier.TALL) {
            rv.setTextViewText(
                    R.id.tasks_hero_count,
                    data.todayCompleted + "/" + data.todayTotal + (en ? " done" : " xong")
            );
            rv.setTextViewText(R.id.tasks_sub_badge, pct + "%");
            rv.setProgressBar(R.id.tasks_progress_bar, 100, pct, false);
        } else {
            rv.setTextViewText(
                    R.id.tasks_hero_count,
                    data.todayCompleted + "/" + data.todayTotal + (en ? " completed" : " hoàn thành")
            );
            rv.setTextViewText(R.id.tasks_sub_badge, pct + "%");
            rv.setProgressBar(R.id.tasks_progress_bar, 100, pct, false);
        }

        int layoutSlots = getLayoutMaxRowSlots(tier);
        int visibleBudget = getVisibleRowBudget(context, tier, heightDp, data.todayTotal);

        if (!data.hasSnapshot || !data.isLoggedIn || data.todayTasks.isEmpty()) {
            rv.setViewVisibility(R.id.tasks_list_container, View.GONE);
            rv.setViewVisibility(R.id.tasks_empty_container, View.VISIBLE);
            rv.setViewVisibility(R.id.tasks_footer_more, View.GONE);

            String emptyMsg;
            if (!data.hasSnapshot) {
                emptyMsg = en
                        ? "Open SmartTask to sync today's tasks"
                        : "Mở SmartTask để đồng bộ công việc";
            } else if (!data.isLoggedIn) {
                emptyMsg = en
                        ? "Sign in to SmartTask to view today's tasks"
                        : "Đăng nhập SmartTask để xem công việc hôm nay";
            } else if (data.upcoming7DaysCount == 0) {
                emptyMsg = en
                        ? "No tasks in the next 7 days!"
                        : "Không có việc gì trong 7 ngày tới!";
            } else {
                emptyMsg = en
                        ? "No tasks scheduled for today!"
                        : "Không có công việc nào hôm nay!";
            }
            rv.setTextViewText(R.id.tasks_empty_text, emptyMsg);
        } else {
            rv.setViewVisibility(R.id.tasks_list_container, View.VISIBLE);
            rv.setViewVisibility(R.id.tasks_empty_container, View.GONE);

            int completedPillBg = getColorCompat(context, R.color.widget_surface_card);
            int completedPillText = getColorCompat(context, R.color.widget_text_muted);

            int count = Math.min(data.todayTasks.size(), visibleBudget);
            for (int i = 0; i < layoutSlots; i++) {
                if (i < count) {
                    SmartTaskWidgetData.TaskItem task = data.todayTasks.get(i);
                    rv.setViewVisibility(TASK_ROW_IDS[i], View.VISIBLE);

                    String pillText = task.timeLabel.isEmpty()
                            ? (en ? "All day" : "Cả ngày")
                            : task.timeLabel;
                    rv.setTextViewText(TASK_TIME_IDS[i], pillText);
                    rv.setTextViewText(TASK_TITLE_IDS[i], task.title);

                    if (task.completed) {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            rv.setColorStateList(
                                    TASK_TIME_IDS[i],
                                    "setBackgroundTintList",
                                    ColorStateList.valueOf(completedPillBg)
                            );
                            rv.setTextColor(TASK_TIME_IDS[i], completedPillText);
                        } else {
                            rv.setTextColor(TASK_TIME_IDS[i], Color.WHITE);
                        }
                        rv.setInt(
                                TASK_TITLE_IDS[i],
                                "setPaintFlags",
                                Paint.ANTI_ALIAS_FLAG | Paint.STRIKE_THRU_TEXT_FLAG
                        );
                        rv.setViewVisibility(TASK_DONE_ICON_IDS[i], View.VISIBLE);
                    } else {
                        int safePillColor = ensureReadablePillColor(task.colorInt);
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            rv.setColorStateList(
                                    TASK_TIME_IDS[i],
                                    "setBackgroundTintList",
                                    ColorStateList.valueOf(safePillColor)
                            );
                        }
                        rv.setTextColor(TASK_TIME_IDS[i], Color.WHITE);
                        rv.setInt(TASK_TITLE_IDS[i], "setPaintFlags", Paint.ANTI_ALIAS_FLAG);
                        rv.setViewVisibility(TASK_DONE_ICON_IDS[i], View.GONE);
                    }
                } else {
                    rv.setViewVisibility(TASK_ROW_IDS[i], View.GONE);
                }
            }

            int remaining = Math.max(0, data.todayTotal - count);
            if (remaining > 0) {
                rv.setViewVisibility(R.id.tasks_footer_more, View.VISIBLE);
                String footerText = (tier == SizeTier.COMPACT || tier == SizeTier.TALL)
                        ? (en ? ("+" + remaining + " more") : ("+" + remaining + " việc khác"))
                        : (en ? ("+" + remaining + " more tasks today")
                                : ("+" + remaining + " công việc khác hôm nay"));
                rv.setTextViewText(R.id.tasks_footer_more, footerText);
            } else {
                rv.setViewVisibility(R.id.tasks_footer_more, View.GONE);
            }
        }

        if (useFillInIntents) {
            rv.setOnClickFillInIntent(
                    R.id.page_root,
                    createFillInIntent(SmartTaskWidgetProvider.CLICK_OPEN_TASKS)
            );
            rv.setOnClickFillInIntent(
                    R.id.btn_quick_add,
                    createFillInIntent(SmartTaskWidgetProvider.CLICK_OPEN_ADD_TASK)
            );
        }

        return rv;
    }

    private static RemoteViews buildReportPage(
            Context context,
            SmartTaskWidgetData data,
            SizeTier tier,
            float widthDp,
            float heightDp,
            boolean useFillInIntents
    ) {
        RemoteViews rv = new RemoteViews(context.getPackageName(), getReportLayoutId(tier));
        applyPageViewportSize(rv, heightDp, useFillInIntents);
        boolean en = data.isEnglish;

        if (tier == SizeTier.COMPACT || tier == SizeTier.TALL) {
            rv.setTextViewText(R.id.report_header_title, en ? "REPORT" : "NĂNG SUẤT");
        } else {
            rv.setTextViewText(R.id.report_header_title, en ? "PRODUCTIVITY REPORT" : "BÁO CÁO NĂNG SUẤT");
        }

        boolean hasRealReport = data.hasSnapshot && data.isLoggedIn && data.hasReport;

        if (tier == SizeTier.LARGE) {
            String sub;
            if (!hasRealReport) {
                sub = data.dateLabel;
            } else if (data.streakDays > 0) {
                sub = data.dateLabel + " · 🔥 " + data.streakDays + (en ? "d streak" : " ngày liên tiếp");
            } else {
                sub = (en ? "Daily overview · " : "Tổng quan · ") + data.dateLabel;
            }
            rv.setTextViewText(R.id.report_date_subtitle, sub);
            rv.setTextViewText(R.id.chart_section_title, en ? "7-day trend" : "Xu hướng 7 ngày gần nhất");
        }

        if (hasRealReport) {
            rv.setTextViewText(R.id.report_hero_score, String.valueOf(data.productivityScore));
            rv.setTextViewText(
                    R.id.report_hero_unit,
                    tier == SizeTier.LARGE ? (en ? "/100 pts" : "/100 điểm") : "/100"
            );
            rv.setProgressBar(R.id.report_progress_bar, 100, data.productivityScore, false);

            String pillText = data.statusBadge;
            if (tier == SizeTier.COMPACT && data.streakDays > 0) {
                pillText = "🔥 " + data.streakDays + (en ? "d" : " ngày");
            } else if (pillText.isEmpty()) {
                pillText = data.reportCompletedTasks + "/" + data.reportTotalTasks;
            }
            rv.setTextViewText(R.id.report_status_pill, pillText);
            rv.setViewVisibility(R.id.report_status_pill, View.VISIBLE);
        } else {
            rv.setTextViewText(R.id.report_hero_score, "--");
            rv.setTextViewText(R.id.report_hero_unit, "/100");
            rv.setProgressBar(R.id.report_progress_bar, 100, 0, false);
            rv.setViewVisibility(R.id.report_status_pill, View.GONE);
        }

        String doneVal = hasRealReport ? (data.reportCompletedTasks + "/" + data.reportTotalTasks) : "--";
        String onTimeVal = hasRealReport ? data.onTimeRateLabel : "--";
        String focusVal = hasRealReport ? data.focusLabel : "--";

        if (tier == SizeTier.COMPACT) {
            String compactKpi = hasRealReport
                    ? (doneVal + (en ? " tasks · " : " việc · ") + focusVal)
                    : "";
            rv.setTextViewText(R.id.report_compact_kpis, compactKpi);
        } else if (tier == SizeTier.WIDE) {
            rv.setTextViewText(R.id.kpi_done_label, en ? "Done" : "Hoàn thành");
            rv.setTextViewText(R.id.kpi_done_value, doneVal);
            rv.setTextViewText(R.id.kpi_focus_label, en ? "Focus" : "Tập trung");
            rv.setTextViewText(R.id.kpi_focus_value, focusVal);
            rv.setTextViewText(R.id.kpi_ontime_label, en ? "On-time" : "Đúng hạn");
            rv.setTextViewText(R.id.kpi_ontime_value, onTimeVal);
        } else {
            rv.setTextViewText(R.id.kpi_done_label, en ? "Done" : "Hoàn thành");
            rv.setTextViewText(R.id.kpi_done_value, doneVal);
            rv.setTextViewText(R.id.kpi_ontime_label, en ? "On-time" : "Đúng hạn");
            rv.setTextViewText(R.id.kpi_ontime_value, onTimeVal);
            rv.setTextViewText(R.id.kpi_focus_label, en ? "Focus" : "Tập trung");
            rv.setTextViewText(R.id.kpi_focus_value, focusVal);
        }

        // Determine if 7-Day Trend Bars should be displayed based on available vertical space
        boolean showTrends = false;
        if (tier != SizeTier.COMPACT) {
            boolean hasTrends = hasRealReport && !data.weeklyTrends.isEmpty();
            if (tier == SizeTier.WIDE) {
                showTrends = hasTrends && heightDp >= 175f;
            } else if (tier == SizeTier.TALL) {
                showTrends = hasTrends && heightDp >= 295f;
            } else if (tier == SizeTier.LARGE) {
                showTrends = hasTrends && heightDp >= 285f;
            }

            if (showTrends) {
                rv.setViewVisibility(R.id.report_trends_container, View.VISIBLE);
                bindTrendBars(rv, data.weeklyTrends);
            } else {
                rv.setViewVisibility(R.id.report_trends_container, View.GONE);
            }
        }

        // Header for Today's Evaluation Card
        String aiTitle = en ? "Today's review" : "Đánh giá hôm nay";
        rv.setTextViewText(R.id.report_ai_title, aiTitle);

        // Dynamically calculate Gemini AI feedback line capacity from exact widget dimensions
        String primaryAiText = resolvePrimaryAiFeedback(data, hasRealReport, en);
        String extraAiText = resolveSecondaryAiFeedback(data, hasRealReport, en);
        bindAdaptiveAiContent(context, rv, tier, widthDp, heightDp, showTrends, primaryAiText, extraAiText);

        if (useFillInIntents) {
            rv.setOnClickFillInIntent(
                    R.id.page_root,
                    createFillInIntent(SmartTaskWidgetProvider.CLICK_OPEN_ANALYTICS)
            );
        }

        return rv;
    }

    private static void bindTrendBars(RemoteViews rv, List<SmartTaskWidgetData.TrendItem> trends) {
        int offset = Math.max(0, 7 - trends.size());
        for (int i = 0; i < 7; i++) {
            int idx = i - offset;
            if (idx >= 0 && idx < trends.size()) {
                SmartTaskWidgetData.TrendItem item = trends.get(idx);
                rv.setTextViewText(TREND_DAY_IDS[i], item.label);
                rv.setImageViewResource(
                        TREND_BAR_IDS[i],
                        item.isToday
                                ? R.drawable.widget_bar_clip_accent
                                : R.drawable.widget_bar_clip_tonal
                );
                int level = item.value <= 0
                        ? 600
                        : Math.max(1200, Math.min(10000, item.value * 100));
                rv.setInt(TREND_BAR_IDS[i], "setImageLevel", level);
            } else {
                rv.setTextViewText(TREND_DAY_IDS[i], "");
                rv.setInt(TREND_BAR_IDS[i], "setImageLevel", 0);
            }
        }
    }

    private static void bindAdaptiveAiContent(
            Context context,
            RemoteViews rv,
            SizeTier tier,
            float widthDp,
            float heightDp,
            boolean showTrends,
            String primaryAiText,
            String extraAiText
    ) {
        float fontScale = Math.max(1.0f, context.getResources().getConfiguration().fontScale);
        float aiTextAreaHeightDp;
        float lineHeightDp;
        float aiColWidthDp;

        float safeH = Math.max(88f, heightDp - 22f);
        float safeW = Math.max(96f, widthDp - 10f);
        switch (tier) {
            case WIDE:
                aiTextAreaHeightDp = safeH - 98f;
                lineHeightDp = 15.8f * fontScale;
                aiColWidthDp = Math.max(92f, (safeW - 36f) * 0.56f - 20f);
                break;
            case TALL:
                aiTextAreaHeightDp = safeH - (showTrends ? 240f : 186f);
                lineHeightDp = 15.8f * fontScale;
                aiColWidthDp = Math.max(96f, safeW - 44f);
                break;
            case LARGE: {
                float rem = Math.max(50f, safeH - 210f);
                float aiCardH = showTrends ? (rem * (1.15f / 2.0f)) : rem;
                aiTextAreaHeightDp = aiCardH - 40f;
                lineHeightDp = 16.5f * fontScale;
                aiColWidthDp = Math.max(150f, safeW - 50f);
                break;
            }
            default: // COMPACT
                aiTextAreaHeightDp = safeH - 108f;
                lineHeightDp = 14.6f * fontScale;
                aiColWidthDp = Math.max(86f, safeW - 38f);
                break;
        }

        int totalLineBudget = Math.max(2, (int) Math.floor(aiTextAreaHeightDp / lineHeightDp));
        float charsPerLine = Math.max(14f, aiColWidthDp / 5.8f);
        int estPrimaryLines = Math.max(1, (int) Math.ceil(primaryAiText.length() / charsPerLine));

        rv.setTextViewText(R.id.report_ai_feedback, primaryAiText);

        boolean canShowExtra = !extraAiText.isEmpty()
                && totalLineBudget >= 5
                && ((totalLineBudget - estPrimaryLines) >= 2 || totalLineBudget >= 8);

        if (canShowExtra) {
            int primaryMaxLines = Math.max(3, Math.min(estPrimaryLines + 1, totalLineBudget - 2));
            int usedByPrimary = Math.min(estPrimaryLines, primaryMaxLines);
            int extraMaxLines = Math.max(2, totalLineBudget - usedByPrimary);

            rv.setInt(R.id.report_ai_feedback, "setMaxLines", primaryMaxLines);
            rv.setViewVisibility(R.id.report_ai_extra, View.VISIBLE);
            rv.setTextViewText(R.id.report_ai_extra, extraAiText);
            rv.setInt(R.id.report_ai_extra, "setMaxLines", extraMaxLines);
        } else {
            rv.setInt(R.id.report_ai_feedback, "setMaxLines", totalLineBudget);
            rv.setViewVisibility(R.id.report_ai_extra, View.GONE);
        }
    }

    private static String resolvePrimaryAiFeedback(
            SmartTaskWidgetData data,
            boolean hasRealReport,
            boolean en
    ) {
        if (!data.hasSnapshot) {
            return en
                    ? "Open SmartTask to sync your daily report."
                    : "Mở SmartTask để đồng bộ báo cáo hôm nay.";
        }
        if (!data.isLoggedIn) {
            return en
                    ? "Sign in to view today's evaluation."
                    : "Đăng nhập để xem đánh giá hôm nay.";
        }
        if (!hasRealReport) {
            return en
                    ? "Tap to load today's productivity report & evaluation."
                    : "Chạm để tải báo cáo và đánh giá hôm nay.";
        }
        if (!data.aiFeedback.isEmpty()) {
            return data.aiFeedback;
        }
        if (!data.aiStrengths.isEmpty()) {
            return (en ? "Strengths: " : "Điểm mạnh: ") + data.aiStrengths;
        }
        if (!data.aiImprovementTips.isEmpty()) {
            return (en ? "Tips: " : "Gợi ý: ") + data.aiImprovementTips;
        }
        return en
                ? "Tap to view detailed evaluation in SmartTask."
                : "Chạm để xem đánh giá chi tiết hôm nay.";
    }

    private static String resolveSecondaryAiFeedback(
            SmartTaskWidgetData data,
            boolean hasRealReport,
            boolean en
    ) {
        if (!hasRealReport || data.aiFeedback.isEmpty()) {
            return "";
        }
        if (!data.aiStrengths.isEmpty()) {
            return (en ? "Strengths: " : "Điểm mạnh: ") + data.aiStrengths;
        }
        if (!data.aiImprovementTips.isEmpty()) {
            return (en ? "Tips: " : "Gợi ý: ") + data.aiImprovementTips;
        }
        return "";
    }

    /**
     * Đảm bảo màu nền viên thuốc giờ luôn đủ độ tương phản >= 4.8:1 với chữ trắng #FFFFFF
     * ở cả Light Mode lẫn Dark Mode.
     */
    private static int ensureReadablePillColor(int rawColor) {
        int r = Color.red(rawColor);
        int g = Color.green(rawColor);
        int b = Color.blue(rawColor);
        float[] hsv = new float[3];
        Color.RGBToHSV(r, g, b, hsv);

        int candidate = Color.rgb(r, g, b);
        for (int step = 0; step < 12; step++) {
            double lum = relativeLuminance(candidate);
            double contrastWithWhite = 1.05 / (lum + 0.05);
            if (contrastWithWhite >= 4.8) {
                return candidate;
            }
            hsv[2] = Math.max(0.24f, hsv[2] * 0.86f);
            hsv[1] = Math.min(0.85f, Math.max(hsv[1], 0.35f));
            candidate = Color.HSVToColor(hsv);
        }
        return candidate;
    }

    private static double relativeLuminance(int color) {
        double r = linearizeChannel(Color.red(color) / 255.0);
        double g = linearizeChannel(Color.green(color) / 255.0);
        double b = linearizeChannel(Color.blue(color) / 255.0);
        return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    }

    private static double linearizeChannel(double c) {
        return c <= 0.03928 ? (c / 12.92) : Math.pow((c + 0.055) / 1.055, 2.4);
    }

    @SuppressWarnings("deprecation")
    private static int getColorCompat(Context context, int resId) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            return context.getColor(resId);
        }
        return context.getResources().getColor(resId);
    }

    private static void bindDirectLegacyIntents(
            Context context,
            int appWidgetId,
            RemoteViews tasksPage,
            RemoteViews reportPage
    ) {
        tasksPage.setOnClickPendingIntent(
                R.id.page_root,
                createDirectPendingIntent(context, appWidgetId, SmartTaskWidgetProvider.CLICK_OPEN_TASKS, 1)
        );
        tasksPage.setOnClickPendingIntent(
                R.id.btn_quick_add,
                createDirectPendingIntent(context, appWidgetId, SmartTaskWidgetProvider.CLICK_OPEN_ADD_TASK, 2)
        );
        reportPage.setOnClickPendingIntent(
                R.id.page_root,
                createDirectPendingIntent(context, appWidgetId, SmartTaskWidgetProvider.CLICK_OPEN_ANALYTICS, 3)
        );
    }

    private static Intent createFillInIntent(String clickAction) {
        Intent fillIn = new Intent();
        fillIn.putExtra(SmartTaskWidgetProvider.EXTRA_CLICK_ACTION, clickAction);
        return fillIn;
    }

    private static PendingIntent createCollectionTemplatePendingIntent(Context context, int appWidgetId) {
        Intent intent = new Intent(context, SmartTaskWidgetProvider.class);
        intent.setAction(SmartTaskWidgetProvider.ACTION_WIDGET_CLICK);
        intent.putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId);
        intent.setData(Uri.parse("smarttask://widget/template/" + appWidgetId));

        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            flags |= PendingIntent.FLAG_MUTABLE;
        }
        return PendingIntent.getBroadcast(context, appWidgetId * 10, intent, flags);
    }

    static PendingIntent createDirectPendingIntent(
            Context context,
            int appWidgetId,
            String clickAction,
            int slotOffset
    ) {
        Intent intent = new Intent(context, SmartTaskWidgetProvider.class);
        intent.setAction(SmartTaskWidgetProvider.ACTION_WIDGET_CLICK);
        intent.putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId);
        intent.putExtra(SmartTaskWidgetProvider.EXTRA_CLICK_ACTION, clickAction);
        intent.setData(Uri.parse("smarttask://widget/direct/" + appWidgetId + "/" + clickAction));

        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags |= PendingIntent.FLAG_IMMUTABLE;
        }
        return PendingIntent.getBroadcast(context, appWidgetId * 10 + slotOffset, intent, flags);
    }
}
