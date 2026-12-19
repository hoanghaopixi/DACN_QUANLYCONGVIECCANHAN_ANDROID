package com.hhpc.smarttask_android.widget;

import android.app.Activity;
import android.appwidget.AppWidgetManager;
import android.content.Intent;
import android.os.Build;
import android.os.Bundle;
import android.text.Editable;
import android.text.TextWatcher;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.BaseAdapter;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ListView;
import android.widget.TextView;

import androidx.annotation.Nullable;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowInsetsCompat;

import com.hhpc.smarttask_android.MainActivity;
import com.hhpc.smarttask_android.R;

import java.text.Normalizer;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.regex.Pattern;

/**
 * Mandatory AppWidget Configuration Activity for SmartTask Notes Widget.
 * Requires the user to choose which Note will be rendered directly inside this widget instance,
 * and also supports reconfiguring / switching the displayed Note at any time.
 */
public class SmartNoteWidgetConfigActivity extends Activity {

    private int appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID;
    private int currentBoundNoteId = -1;
    private boolean isEnglish = false;

    private final List<SmartNoteWidgetData.NoteRow> allNotes = new ArrayList<>();
    private final List<SmartNoteWidgetData.NoteRow> filteredNotes = new ArrayList<>();

    private NoteChoiceAdapter adapter;
    private ListView listView;
    private LinearLayout emptyContainer;
    private EditText searchInput;

    @Override
    protected void onCreate(@Nullable Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        // Default to CANCELED so pressing Back aborts placing an unconfigured widget.
        setResult(RESULT_CANCELED);

        Intent intent = getIntent();
        if (intent != null) {
            appWidgetId = intent.getIntExtra(
                    AppWidgetManager.EXTRA_APPWIDGET_ID,
                    AppWidgetManager.INVALID_APPWIDGET_ID
            );
        }
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish();
            return;
        }

        SmartNoteWidgetData data = SmartNoteWidgetData.load(this);
        isEnglish = data.isEnglish;
        currentBoundNoteId = SmartNoteWidgetData.getBoundNoteId(this, appWidgetId);

        // If the user explicitly tapped "Pin this note to Home Screen" inside SmartTask
        // just seconds ago and this is a brand-new unbound widget, bind it immediately
        // without asking them to select the exact same note twice.
        if (currentBoundNoteId <= 0 && data.isLoggedIn) {
            int pendingNoteId = SmartNoteWidgetData.consumeFreshPendingPinNoteId(this);
            if (pendingNoteId > 0) {
                SmartNoteWidgetData.NoteRow preselected = data.findNoteById(this, pendingNoteId);
                if (preselected != null) {
                    applySelectionAndFinish(preselected);
                    return;
                }
            }
        }

        setContentView(R.layout.activity_note_widget_config);
        applySystemBarInsets();

        TextView titleView = findViewById(R.id.config_title);
        TextView subtitleView = findViewById(R.id.config_subtitle);
        TextView closeBtn = findViewById(R.id.btn_config_close);
        searchInput = findViewById(R.id.config_search_input);
        listView = findViewById(R.id.config_notes_list);
        emptyContainer = findViewById(R.id.config_empty_container);
        TextView emptyTitle = findViewById(R.id.config_empty_title);
        TextView emptyDesc = findViewById(R.id.config_empty_desc);
        TextView openAppBtn = findViewById(R.id.btn_open_smarttask);

        if (isEnglish) {
            titleView.setText(currentBoundNoteId > 0
                    ? "Change Widget Note"
                    : "Choose Note for Widget");
            subtitleView.setText("The selected note's content will be shown directly on your Home Screen");
            searchInput.setHint("Search notes by title or content...");
            emptyTitle.setText(data.isLoggedIn
                    ? "No notes available yet"
                    : "Sign in to sync your notes");
            emptyDesc.setText("Open SmartTask AI to sync or create a note, then come back to select it.");
            openAppBtn.setText("Open SmartTask AI");
        } else {
            titleView.setText(currentBoundNoteId > 0
                    ? "Đổi ghi chú hiển thị"
                    : "Chọn ghi chú cho Widget");
            subtitleView.setText("Nội dung ghi chú bạn chọn sẽ hiển thị trực tiếp trên màn hình chính");
            searchInput.setHint("Tìm ghi chú theo tiêu đề hoặc nội dung...");
            emptyTitle.setText(data.isLoggedIn
                    ? "Chưa có ghi chú nào"
                    : "Mở SmartTask để đồng bộ ghi chú");
            emptyDesc.setText("Hãy mở SmartTask AI để đồng bộ hoặc tạo ghi chú mới, sau đó chọn lại.");
            openAppBtn.setText("Mở SmartTask AI");
        }

        closeBtn.setOnClickListener(v -> finish());
        openAppBtn.setOnClickListener(v -> {
            Intent launch = new Intent(this, MainActivity.class);
            launch.putExtra(MainActivity.EXTRA_WIDGET_ROUTE, "notes");
            launch.addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK
                            | Intent.FLAG_ACTIVITY_CLEAR_TOP
                            | Intent.FLAG_ACTIVITY_SINGLE_TOP
            );
            startActivity(launch);
            finish();
        });

        allNotes.clear();
        if (data.isLoggedIn) {
            allNotes.addAll(data.getAllSelectableNotes(this));
        }

        adapter = new NoteChoiceAdapter();
        listView.setAdapter(adapter);
        listView.setOnItemClickListener((parent, view, position, id) -> {
            if (position >= 0 && position < filteredNotes.size()) {
                applySelectionAndFinish(filteredNotes.get(position));
            }
        });

        searchInput.addTextChangedListener(new TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

            @Override
            public void onTextChanged(CharSequence s, int start, int before, int count) {
                filterNotes(s != null ? s.toString() : "");
            }

            @Override
            public void afterTextChanged(Editable s) {}
        });

        filterNotes("");
    }

    private void applySystemBarInsets() {
        View root = findViewById(R.id.config_root);
        if (root == null) return;
        final int baseLeft = root.getPaddingLeft();
        final int baseTop = root.getPaddingTop();
        final int baseRight = root.getPaddingRight();
        final int baseBottom = root.getPaddingBottom();

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.KITKAT_WATCH) {
            ViewCompat.setOnApplyWindowInsetsListener(root, (v, insets) -> {
                Insets bars = insets.getInsets(WindowInsetsCompat.Type.systemBars());
                v.setPadding(
                        baseLeft + bars.left,
                        baseTop + bars.top,
                        baseRight + bars.right,
                        baseBottom + bars.bottom
                );
                return insets;
            });
            ViewCompat.requestApplyInsets(root);
        }
    }

    private static final Pattern DIACRITICS_PATTERN =
            Pattern.compile("\\p{InCombiningDiacriticalMarks}+");

    private static String normalizeVietnameseSearch(@Nullable String input) {
        if (input == null || input.isEmpty()) return "";
        String normalized = Normalizer.normalize(input, Normalizer.Form.NFD);
        String stripped = DIACRITICS_PATTERN.matcher(normalized).replaceAll("");
        return stripped
                .replace('đ', 'd')
                .replace('Đ', 'D')
                .toLowerCase(Locale.ROOT);
    }

    private void filterNotes(String rawQuery) {
        String query = normalizeVietnameseSearch(rawQuery).trim();
        filteredNotes.clear();
        for (SmartNoteWidgetData.NoteRow row : allNotes) {
            if (query.isEmpty()) {
                filteredNotes.add(row);
                continue;
            }
            String title = normalizeVietnameseSearch(row.title);
            String body = normalizeVietnameseSearch(row.body);
            String preview = normalizeVietnameseSearch(row.preview);
            if (title.contains(query) || body.contains(query) || preview.contains(query)) {
                filteredNotes.add(row);
            }
        }

        if (allNotes.isEmpty()) {
            searchInput.setVisibility(View.GONE);
            listView.setVisibility(View.GONE);
            emptyContainer.setVisibility(View.VISIBLE);
        } else if (filteredNotes.isEmpty()) {
            searchInput.setVisibility(View.VISIBLE);
            listView.setVisibility(View.GONE);
            emptyContainer.setVisibility(View.VISIBLE);
        } else {
            searchInput.setVisibility(View.VISIBLE);
            listView.setVisibility(View.VISIBLE);
            emptyContainer.setVisibility(View.GONE);
        }
        adapter.notifyDataSetChanged();
    }

    private void applySelectionAndFinish(SmartNoteWidgetData.NoteRow selectedNote) {
        SmartNoteWidgetData.bindNoteToWidget(this, appWidgetId, selectedNote);
        AppWidgetManager manager = AppWidgetManager.getInstance(this);
        SmartNoteWidgetProvider.updateSingleWidget(this, manager, appWidgetId);

        Intent resultValue = new Intent();
        resultValue.putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId);
        setResult(RESULT_OK, resultValue);
        finish();
    }

    private static final class NoteViewHolder {
        final View card;
        final TextView titleView;
        final TextView dateView;
        final TextView selectedBadge;
        final TextView previewView;

        NoteViewHolder(View view) {
            this.card = view.findViewById(R.id.choice_card);
            this.titleView = view.findViewById(R.id.choice_title);
            this.dateView = view.findViewById(R.id.choice_date);
            this.selectedBadge = view.findViewById(R.id.choice_selected_badge);
            this.previewView = view.findViewById(R.id.choice_preview);
        }
    }

    private class NoteChoiceAdapter extends BaseAdapter {
        @Override
        public int getCount() {
            return filteredNotes.size();
        }

        @Override
        public Object getItem(int position) {
            return filteredNotes.get(position);
        }

        @Override
        public long getItemId(int position) {
            return filteredNotes.get(position).id;
        }

        @Override
        public View getView(int position, View convertView, ViewGroup parent) {
            View view = convertView;
            NoteViewHolder holder;
            if (view == null) {
                view = LayoutInflater.from(SmartNoteWidgetConfigActivity.this)
                        .inflate(R.layout.item_note_widget_choice, parent, false);
                holder = new NoteViewHolder(view);
                view.setTag(holder);
            } else {
                holder = (NoteViewHolder) view.getTag();
            }
            SmartNoteWidgetData.NoteRow row = filteredNotes.get(position);
            boolean isSelected = row.id > 0 && row.id == currentBoundNoteId;

            holder.card.setBackgroundResource(isSelected
                    ? R.drawable.widget_config_item_selected_bg
                    : R.drawable.widget_config_item_bg);

            String prefix = row.isLocked ? "🔒 " : (row.isPinned ? "📌 " : "");
            String title = (row.title == null || row.title.trim().isEmpty())
                    ? (isEnglish ? "Untitled" : "Chưa có tiêu đề")
                    : row.title.trim();
            holder.titleView.setText(prefix + title);

            String dateLabel = row.updatedLabel != null ? row.updatedLabel.trim() : "";
            if (!dateLabel.isEmpty()) {
                holder.dateView.setVisibility(View.VISIBLE);
                holder.dateView.setText(dateLabel);
            } else {
                holder.dateView.setVisibility(View.GONE);
            }

            holder.selectedBadge.setVisibility(isSelected ? View.VISIBLE : View.GONE);

            String snippet = row.preview != null && !row.preview.trim().isEmpty()
                    ? row.preview.trim()
                    : (row.body != null ? row.body.trim().replaceAll("\\s+", " ") : "");
            if (snippet.isEmpty()) {
                snippet = isEnglish ? "Empty note" : "Ghi chú trống";
            }
            holder.previewView.setText(snippet);
            return view;
        }
    }
}
