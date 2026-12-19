package com.hhpc.smarttask_android.widget;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Color;

import org.json.JSONArray;
import org.json.JSONObject;

import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Collections;
import java.util.List;
import java.util.Locale;

public final class SmartTaskWidgetData {
    public static final String PREFS_NAME = "smarttask_home_widget_prefs";
    public static final String KEY_SNAPSHOT_JSON = "widget_snapshot_json";
    private static final String KEY_LEGACY_PAGE_PREFIX = "legacy_page_";

    public static final class TaskItem {
        public final int id;
        public final String title;
        public final String timeLabel;
        public final boolean completed;
        public final String priority;
        public final int colorInt;

        public TaskItem(int id, String title, String timeLabel, boolean completed, String priority, int colorInt) {
            this.id = id;
            this.title = title;
            this.timeLabel = timeLabel;
            this.completed = completed;
            this.priority = priority;
            this.colorInt = colorInt;
        }
    }

    public static final class TrendItem {
        public final String label;
        public final int value;
        public final boolean isToday;

        public TrendItem(String label, int value, boolean isToday) {
            this.label = label;
            this.value = value;
            this.isToday = isToday;
        }
    }

    public final boolean hasSnapshot;
    public final boolean isLoggedIn;
    public final boolean isEnglish;
    public final String dateLabel;
    public final int todayTotal;
    public final int todayCompleted;
    public final int todayPending;
    public final int overdueCount;
    public final int upcoming7DaysCount;
    public final List<TaskItem> todayTasks;

    public final boolean hasReport;
    public final int productivityScore;
    public final int reportCompletedTasks;
    public final int reportTotalTasks;
    public final String onTimeRateLabel;
    public final int focusMinutes;
    public final String focusLabel;
    public final int streakDays;
    public final String statusBadge;
    public final String aiFeedback;
    public final String aiStrengths;
    public final String aiImprovementTips;
    public final List<TrendItem> weeklyTrends;

    private SmartTaskWidgetData(
            boolean hasSnapshot,
            boolean isLoggedIn,
            boolean isEnglish,
            String dateLabel,
            int todayTotal,
            int todayCompleted,
            int todayPending,
            int overdueCount,
            int upcoming7DaysCount,
            List<TaskItem> todayTasks,
            boolean hasReport,
            int productivityScore,
            int reportCompletedTasks,
            int reportTotalTasks,
            String onTimeRateLabel,
            int focusMinutes,
            String focusLabel,
            int streakDays,
            String statusBadge,
            String aiFeedback,
            String aiStrengths,
            String aiImprovementTips,
            List<TrendItem> weeklyTrends
    ) {
        this.hasSnapshot = hasSnapshot;
        this.isLoggedIn = isLoggedIn;
        this.isEnglish = isEnglish;
        this.dateLabel = dateLabel;
        this.todayTotal = todayTotal;
        this.todayCompleted = todayCompleted;
        this.todayPending = todayPending;
        this.overdueCount = overdueCount;
        this.upcoming7DaysCount = upcoming7DaysCount;
        this.todayTasks = todayTasks;
        this.hasReport = hasReport;
        this.productivityScore = productivityScore;
        this.reportCompletedTasks = reportCompletedTasks;
        this.reportTotalTasks = reportTotalTasks;
        this.onTimeRateLabel = onTimeRateLabel;
        this.focusMinutes = focusMinutes;
        this.focusLabel = focusLabel;
        this.streakDays = streakDays;
        this.statusBadge = statusBadge;
        this.aiFeedback = aiFeedback;
        this.aiStrengths = aiStrengths;
        this.aiImprovementTips = aiImprovementTips;
        this.weeklyTrends = weeklyTrends;
    }

    public static void saveSnapshotJson(Context context, String json) {
        SharedPreferences prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        prefs.edit().putString(KEY_SNAPSHOT_JSON, json).apply();
    }

    public static void clearSnapshot(Context context) {
        SharedPreferences prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        try {
            JSONObject loggedOut = new JSONObject();
            loggedOut.put("isLoggedIn", false);
            loggedOut.put("isEnglish", load(context).isEnglish);
            prefs.edit().putString(KEY_SNAPSHOT_JSON, loggedOut.toString()).apply();
        } catch (Exception ignored) {
            prefs.edit().remove(KEY_SNAPSHOT_JSON).apply();
        }
    }

    public static int getLegacyPage(Context context, int appWidgetId) {
        SharedPreferences prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        return prefs.getInt(KEY_LEGACY_PAGE_PREFIX + appWidgetId, 0);
    }

    public static void setLegacyPage(Context context, int appWidgetId, int page) {
        SharedPreferences prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        prefs.edit().putInt(KEY_LEGACY_PAGE_PREFIX + appWidgetId, page).apply();
    }

    public static void removeLegacyPage(Context context, int appWidgetId) {
        SharedPreferences prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        prefs.edit().remove(KEY_LEGACY_PAGE_PREFIX + appWidgetId).apply();
    }

    public static SmartTaskWidgetData load(Context context) {
        SharedPreferences prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        String raw = prefs.getString(KEY_SNAPSHOT_JSON, null);
        boolean deviceEnglish = "en".equalsIgnoreCase(java.util.Locale.getDefault().getLanguage());
        if (raw == null || raw.trim().isEmpty()) {
            return createEmptyState(false, false, deviceEnglish);
        }

        try {
            JSONObject root = new JSONObject(raw);
            boolean isLoggedIn = root.optBoolean("isLoggedIn", false);
            boolean isEnglish = root.optBoolean("isEnglish", deviceEnglish);
            if (!isLoggedIn) {
                return createEmptyState(true, false, isEnglish);
            }

            String dateLabel = root.optString("dateLabel", buildDefaultDateLabel(isEnglish));
            int todayTotal = Math.max(0, root.optInt("todayTotal", 0));
            int todayCompleted = Math.max(0, root.optInt("todayCompleted", 0));
            int todayPending = Math.max(0, root.optInt("todayPending", Math.max(0, todayTotal - todayCompleted)));
            int overdueCount = Math.max(0, root.optInt("overdueCount", 0));
            int upcoming7DaysCount = Math.max(0, root.optInt("upcoming7DaysCount", 0));

            List<TaskItem> tasks = new ArrayList<>();
            JSONArray tasksArr = root.optJSONArray("todayTasks");
            if (tasksArr != null) {
                for (int i = 0; i < tasksArr.length(); i++) {
                    JSONObject item = tasksArr.optJSONObject(i);
                    if (item == null) continue;
                    int id = item.optInt("id", 0);
                    String title = item.optString("title", "").trim();
                    if (title.isEmpty()) continue;
                    String timeLabel = item.optString("timeLabel", "").trim();
                    boolean completed = item.optBoolean("completed", false);
                    String priority = item.optString("priority", "MEDIUM");
                    int colorInt = parseColorSafe(item.optString("colorHex", "#35594A"));
                    tasks.add(new TaskItem(id, title, timeLabel, completed, priority, colorInt));
                }
            }

            JSONObject reportObj = root.optJSONObject("report");
            boolean hasReport = reportObj != null && reportObj.optBoolean("hasReport", false);
            int score = 0;
            int repCompleted = 0;
            int repTotal = 0;
            String onTimeRateLabel = "--";
            int focusMinutes = 0;
            String focusLabel = isEnglish ? "0m" : "0p";
            int streakDays = 0;
            String statusBadge = "";
            String aiFeedback = "";
            String aiStrengths = "";
            String aiImprovementTips = "";
            List<TrendItem> trends = new ArrayList<>();

            if (hasReport) {
                score = clampPercent(reportObj.optInt("productivityScore", 0));
                repCompleted = Math.max(0, reportObj.optInt("completedTasks", 0));
                repTotal = Math.max(0, reportObj.optInt("totalTasks", 0));
                onTimeRateLabel = reportObj.optString("onTimeRateLabel", "--");
                focusMinutes = Math.max(0, reportObj.optInt("focusMinutes", 0));
                focusLabel = reportObj.optString("focusLabel", formatMinutes(focusMinutes, isEnglish));
                streakDays = Math.max(0, reportObj.optInt("streakDays", 0));
                statusBadge = reportObj.optString("statusBadge", "");
                aiFeedback = reportObj.optString("aiFeedback", "").trim();
                aiStrengths = reportObj.optString("aiStrengths", "").trim();
                aiImprovementTips = reportObj.optString("aiImprovementTips", "").trim();

                JSONArray trendArr = reportObj.optJSONArray("weeklyTrends");
                if (trendArr != null && trendArr.length() > 0) {
                    int start = Math.max(0, trendArr.length() - 7);
                    for (int i = start; i < trendArr.length(); i++) {
                        JSONObject t = trendArr.optJSONObject(i);
                        if (t == null) continue;
                        trends.add(new TrendItem(
                                t.optString("label", ""),
                                clampPercent(t.optInt("value", 0)),
                                t.optBoolean("isToday", i == trendArr.length() - 1)
                        ));
                    }
                }
            }

            return new SmartTaskWidgetData(
                    true,
                    true,
                    isEnglish,
                    dateLabel,
                    todayTotal,
                    todayCompleted,
                    todayPending,
                    overdueCount,
                    upcoming7DaysCount,
                    Collections.unmodifiableList(tasks),
                    hasReport,
                    score,
                    repCompleted,
                    repTotal,
                    onTimeRateLabel,
                    focusMinutes,
                    focusLabel,
                    streakDays,
                    statusBadge,
                    aiFeedback,
                    aiStrengths,
                    aiImprovementTips,
                    Collections.unmodifiableList(trends)
            );
        } catch (Exception ignored) {
            return createEmptyState(false, false, deviceEnglish);
        }
    }

    private static SmartTaskWidgetData createEmptyState(boolean hasSnapshot, boolean isLoggedIn, boolean isEnglish) {
        return new SmartTaskWidgetData(
                hasSnapshot,
                isLoggedIn,
                isEnglish,
                buildDefaultDateLabel(isEnglish),
                0,
                0,
                0,
                0,
                0,
                Collections.emptyList(),
                false,
                0,
                0,
                0,
                "--",
                0,
                "--",
                0,
                "",
                "",
                "",
                "",
                Collections.emptyList()
        );
    }

    private static String buildDefaultDateLabel(boolean isEnglish) {
        Calendar cal = Calendar.getInstance();
        int dow = cal.get(Calendar.DAY_OF_WEEK);
        String ddmm = new SimpleDateFormat("dd/MM", Locale.US).format(cal.getTime());
        if (isEnglish) {
            String[] names = {"", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"};
            return names[dow] + ", " + ddmm;
        }
        String[] names = {"", "Chủ Nhật", "Thứ Hai", "Thứ Ba", "Thứ Tư", "Thứ Năm", "Thứ Sáu", "Thứ Bảy"};
        return names[dow] + ", " + ddmm;
    }

    private static String formatMinutes(int minutes, boolean isEnglish) {
        int safe = Math.max(0, minutes);
        if (safe >= 60) {
            int h = safe / 60;
            int m = safe % 60;
            if (isEnglish) return m > 0 ? (h + "h " + m + "m") : (h + "h");
            return m > 0 ? (h + "h " + m + "p") : (h + "h");
        }
        return isEnglish ? (safe + "m") : (safe + "p");
    }

    private static int clampPercent(int value) {
        return Math.max(0, Math.min(100, value));
    }

    private static int parseColorSafe(String hex) {
        try {
            if (hex != null && !hex.trim().isEmpty()) {
                return Color.parseColor(hex.trim());
            }
        } catch (Exception ignored) {
        }
        return Color.parseColor("#35594A");
    }
}
