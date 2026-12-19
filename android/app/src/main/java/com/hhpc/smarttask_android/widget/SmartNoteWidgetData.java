package com.hhpc.smarttask_android.widget;

import android.content.Context;
import android.content.SharedPreferences;

import androidx.annotation.Nullable;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

public class SmartNoteWidgetData {

    private static final String PREFS_NAME = "smarttask_note_widget_prefs";
    private static final String KEY_SNAPSHOT_JSON = "note_widget_snapshot_json";
    private static final String KEY_NOTE_CACHE_JSON = "note_widget_cache_by_id_json";
    private static final String KEY_BINDING_PREFIX = "note_widget_binding_";
    private static final String KEY_PENDING_PIN_NOTE_ID = "note_widget_pending_pin_id";
    private static final String KEY_PENDING_PIN_TIME_MS = "note_widget_pending_pin_time_ms";

    private static final long PENDING_PIN_TTL_MS = 45_000L;

    public static class NoteRow {
        public final int id;
        public final String title;
        public final String body;
        public final String preview;
        public final String updatedLabel;
        public final boolean isPinned;
        public final boolean isLocked;

        public NoteRow(
                int id,
                String title,
                String body,
                String preview,
                String updatedLabel,
                boolean isPinned,
                boolean isLocked
        ) {
            this.id = id;
            this.title = title;
            this.body = body;
            this.preview = preview;
            this.updatedLabel = updatedLabel;
            this.isPinned = isPinned;
            this.isLocked = isLocked;
        }

        public JSONObject toJson() {
            JSONObject obj = new JSONObject();
            try {
                obj.put("id", id);
                obj.put("title", title != null ? title : "");
                obj.put("body", body != null ? body : "");
                obj.put("preview", preview != null ? preview : "");
                obj.put("updatedLabel", updatedLabel != null ? updatedLabel : "");
                obj.put("isPinned", isPinned);
                obj.put("isLocked", isLocked);
            } catch (Exception ignored) {
            }
            return obj;
        }
    }

    public final boolean isLoggedIn;
    public final boolean isEnglish;
    public final String workspaceName;
    public final int totalCount;
    @Nullable
    public final NoteRow featuredNote;
    public final List<NoteRow> notes;
    private final Map<Integer, NoteRow> notesById;

    public SmartNoteWidgetData(
            boolean isLoggedIn,
            boolean isEnglish,
            String workspaceName,
            int totalCount,
            @Nullable NoteRow featuredNote,
            List<NoteRow> notes
    ) {
        this.isLoggedIn = isLoggedIn;
        this.isEnglish = isEnglish;
        this.workspaceName = workspaceName;
        this.totalCount = totalCount;
        this.featuredNote = featuredNote;
        this.notes = notes;
        Map<Integer, NoteRow> index = new HashMap<>(Math.max(16, notes.size() * 2));
        for (NoteRow row : notes) {
            if (row != null && row.id > 0) {
                index.put(row.id, row);
            }
        }
        if (featuredNote != null && featuredNote.id > 0 && !index.containsKey(featuredNote.id)) {
            index.put(featuredNote.id, featuredNote);
        }
        this.notesById = index;
    }

    @Nullable
    public NoteRow getPrimaryNote() {
        if (featuredNote != null) return featuredNote;
        if (!notes.isEmpty()) return notes.get(0);
        return null;
    }

    @Nullable
    public NoteRow findNoteById(Context context, int noteId) {
        if (noteId <= 0) return null;
        NoteRow indexed = notesById.get(noteId);
        if (indexed != null) {
            return indexed;
        }
        Map<Integer, NoteRow> cached = loadNoteCache(context);
        return cached.get(noteId);
    }

    @Nullable
    public NoteRow resolveNoteForWidget(Context context, int appWidgetId) {
        if (!isLoggedIn) return null;
        int boundId = getBoundNoteId(context, appWidgetId);
        if (boundId > 0) {
            return findNoteById(context, boundId);
        }
        return null;
    }

    public List<NoteRow> getAllSelectableNotes(Context context) {
        LinkedHashMap<Integer, NoteRow> merged = new LinkedHashMap<>();
        for (NoteRow row : notes) {
            if (row.id > 0) {
                merged.put(row.id, row);
            }
        }
        if (featuredNote != null && featuredNote.id > 0 && !merged.containsKey(featuredNote.id)) {
            merged.put(featuredNote.id, featuredNote);
        }
        Map<Integer, NoteRow> cached = loadNoteCache(context);
        for (Map.Entry<Integer, NoteRow> entry : cached.entrySet()) {
            if (entry.getKey() > 0 && !merged.containsKey(entry.getKey())) {
                merged.put(entry.getKey(), entry.getValue());
            }
        }
        return new ArrayList<>(merged.values());
    }

    public static void saveSnapshotJson(Context context, String json) {
        SharedPreferences prefs =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        SharedPreferences.Editor editor = prefs.edit();
        editor.putString(KEY_SNAPSHOT_JSON, json);

        // Merge incoming notes into the persistent note cache so widgets bound to notes
        // in other workspaces keep displaying their selected note cleanly.
        try {
            JSONObject obj = new JSONObject(json);
            JSONObject cacheObj = loadRawCacheObject(prefs);
            JSONArray arr = obj.optJSONArray("notes");
            if (arr != null) {
                for (int i = 0; i < arr.length(); i++) {
                    JSONObject item = arr.optJSONObject(i);
                    if (item != null && item.optInt("id", 0) > 0) {
                        cacheObj.put(String.valueOf(item.optInt("id")), item);
                    }
                }
            }
            JSONObject featured = obj.optJSONObject("featuredNote");
            if (featured != null && featured.optInt("id", 0) > 0) {
                cacheObj.put(String.valueOf(featured.optInt("id")), featured);
            }
            editor.putString(KEY_NOTE_CACHE_JSON, cacheObj.toString());
        } catch (Exception ignored) {
        }
        editor.apply();
    }

    public static void removeCachedNote(Context context, int noteId) {
        if (noteId <= 0) return;
        SharedPreferences prefs =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        try {
            JSONObject cacheObj = loadRawCacheObject(prefs);
            cacheObj.remove(String.valueOf(noteId));
            prefs.edit().putString(KEY_NOTE_CACHE_JSON, cacheObj.toString()).apply();
        } catch (Exception ignored) {
        }
    }

    public static void clearSnapshot(Context context) {
        SharedPreferences prefs =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        SharedPreferences.Editor editor = prefs.edit();
        // Keep the display language only; no notes or bindings survive logout.
        try {
            JSONObject loggedOut = new JSONObject();
            loggedOut.put("isLoggedIn", false);
            loggedOut.put("isEnglish", load(context).isEnglish);
            editor.putString(KEY_SNAPSHOT_JSON, loggedOut.toString());
        } catch (Exception ignored) {
            editor.remove(KEY_SNAPSHOT_JSON);
        }
        editor.remove(KEY_NOTE_CACHE_JSON);
        editor.remove(KEY_PENDING_PIN_NOTE_ID);
        editor.remove(KEY_PENDING_PIN_TIME_MS);
        Map<String, ?> all = prefs.getAll();
        for (String key : all.keySet()) {
            if (key.startsWith(KEY_BINDING_PREFIX)) {
                editor.remove(key);
            }
        }
        editor.apply();
    }

    public static void bindNoteToWidget(Context context, int appWidgetId, NoteRow note) {
        if (appWidgetId <= 0 || note == null || note.id <= 0) return;
        SharedPreferences prefs =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        SharedPreferences.Editor editor = prefs.edit();
        editor.putInt(KEY_BINDING_PREFIX + appWidgetId, note.id);
        try {
            JSONObject cacheObj = loadRawCacheObject(prefs);
            cacheObj.put(String.valueOf(note.id), note.toJson());
            editor.putString(KEY_NOTE_CACHE_JSON, cacheObj.toString());
        } catch (Exception ignored) {
        }
        editor.apply();
    }

    public static int getBoundNoteId(Context context, int appWidgetId) {
        if (appWidgetId <= 0) return -1;
        SharedPreferences prefs =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        return prefs.getInt(KEY_BINDING_PREFIX + appWidgetId, -1);
    }

    public static void removeBoundNoteId(Context context, int appWidgetId) {
        if (appWidgetId <= 0) return;
        SharedPreferences prefs =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        prefs.edit().remove(KEY_BINDING_PREFIX + appWidgetId).apply();
    }

    public static void setPendingPinNoteId(Context context, int noteId) {
        SharedPreferences prefs =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        if (noteId > 0) {
            prefs.edit()
                    .putInt(KEY_PENDING_PIN_NOTE_ID, noteId)
                    .putLong(KEY_PENDING_PIN_TIME_MS, System.currentTimeMillis())
                    .apply();
        } else {
            clearPendingPinNoteId(context);
        }
    }

    public static void clearPendingPinNoteId(Context context) {
        SharedPreferences prefs =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        prefs.edit()
                .remove(KEY_PENDING_PIN_NOTE_ID)
                .remove(KEY_PENDING_PIN_TIME_MS)
                .apply();
    }

    public static int consumeFreshPendingPinNoteId(Context context) {
        SharedPreferences prefs =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        int noteId = prefs.getInt(KEY_PENDING_PIN_NOTE_ID, -1);
        long savedAt = prefs.getLong(KEY_PENDING_PIN_TIME_MS, 0L);
        if (noteId <= 0) return -1;
        long age = System.currentTimeMillis() - savedAt;
        clearPendingPinNoteId(context);
        if (age >= 0L && age <= PENDING_PIN_TTL_MS) {
            return noteId;
        }
        return -1;
    }

    private static JSONObject loadRawCacheObject(SharedPreferences prefs) {
        String raw = prefs.getString(KEY_NOTE_CACHE_JSON, null);
        if (raw != null && !raw.trim().isEmpty()) {
            try {
                return new JSONObject(raw);
            } catch (Exception ignored) {
            }
        }
        return new JSONObject();
    }

    private static Map<Integer, NoteRow> loadNoteCache(Context context) {
        Map<Integer, NoteRow> map = new HashMap<>();
        SharedPreferences prefs =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        JSONObject cacheObj = loadRawCacheObject(prefs);
        Iterator<String> keys = cacheObj.keys();
        while (keys.hasNext()) {
            String key = keys.next();
            NoteRow row = parseRow(cacheObj.optJSONObject(key));
            if (row != null && row.id > 0) {
                map.put(row.id, row);
            }
        }
        return map;
    }

    @Nullable
    private static NoteRow parseRow(@Nullable JSONObject item) {
        if (item == null) return null;
        String preview = item.optString("preview", "");
        String body = item.optString("body", "");
        if (body.trim().isEmpty()) {
            body = preview;
        }
        return new NoteRow(
                item.optInt("id", 0),
                item.optString("title", ""),
                body,
                preview,
                item.optString("updatedLabel", ""),
                item.optBoolean("isPinned", false),
                item.optBoolean("isLocked", false)
        );
    }

    public static SmartNoteWidgetData load(Context context) {
        SharedPreferences prefs =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        String raw = prefs.getString(KEY_SNAPSHOT_JSON, null);
        boolean deviceEnglish = "en".equalsIgnoreCase(java.util.Locale.getDefault().getLanguage());
        if (raw == null || raw.trim().isEmpty()) {
            return new SmartNoteWidgetData(false, deviceEnglish, "", 0, null, new ArrayList<>());
        }
        try {
            JSONObject obj = new JSONObject(raw);
            boolean isLoggedIn = obj.optBoolean("isLoggedIn", true);
            boolean isEnglish = obj.optBoolean("isEnglish", deviceEnglish);
            String workspaceName = obj.optString("workspaceName", "");
            int totalCount = obj.optInt("totalCount", 0);

            List<NoteRow> list = new ArrayList<>();
            JSONArray arr = obj.optJSONArray("notes");
            if (arr != null) {
                for (int i = 0; i < arr.length(); i++) {
                    NoteRow parsed = parseRow(arr.optJSONObject(i));
                    if (parsed != null) list.add(parsed);
                }
            }

            NoteRow featured = parseRow(obj.optJSONObject("featuredNote"));
            if (featured == null && !list.isEmpty()) {
                featured = list.get(0);
            }

            return new SmartNoteWidgetData(
                    isLoggedIn,
                    isEnglish,
                    workspaceName,
                    totalCount,
                    featured,
                    list
            );
        } catch (Exception ignored) {
            return new SmartNoteWidgetData(false, deviceEnglish, "", 0, null, new ArrayList<>());
        }
    }
}
