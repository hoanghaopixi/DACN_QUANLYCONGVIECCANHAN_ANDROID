package com.hhpc.smarttask_android.widget;

import android.app.PendingIntent;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.RectF;
import android.os.Build;
import android.util.DisplayMetrics;
import android.util.Log;
import android.view.ContextThemeWrapper;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.RemoteViews;

import com.hhpc.smarttask_android.R;

import java.io.ByteArrayOutputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.lang.reflect.Constructor;
import java.lang.reflect.Method;
import java.util.Collections;
import java.util.List;

/**
 * Builds a single-card, flat 2D vertical-sliding RemoteCompose AppWidget pager
 * ({@code RemoteViews.DrawInstructions}) on Android 16+ (API 36+).
 *
 * <p>Why RemoteCompose DrawInstructions:
 * <ul>
 *   <li>True 2D flat vertical slide ("dạng trượt") inside one stationary rounded widget card —
 *       zero 3D card-flip rotation ({@code StackView}) and zero halfway stops ({@code ListView}).</li>
 *   <li>{@code TouchExpression.STOP_ENDS} snaps 100% to Page 0 (Today's Tasks) or Page 1
 *       (Productivity Report) even on a gentle vertical flick ("vuốt nhẹ là nhảy xuống luôn").</li>
 *   <li>{@code FILL_PARENT_MAX_WIDTH} / {@code FILL_PARENT_MAX_HEIGHT} scales cleanly during
 *       live responsive widget resize with zero view-recycling blank states.</li>
 * </ul>
 */
final class SmartTaskRemoteComposePager {

    private static final String TAG = "SmartTaskWidgetRC";

    // Host action IDs matched to RemoteViews.setOnClickPendingIntent(actionId, pendingIntent)
    static final int ACTION_ID_OPEN_TASKS = 1001;
    static final int ACTION_ID_OPEN_ADD_TASK = 1002;
    static final int ACTION_ID_OPEN_ANALYTICS = 1003;

    // RemoteCompose binary protocol opcodes (v1.1 / API level 7 baseline)
    private static final int OP_HEADER = 0;
    private static final int OP_MODIFIER_WIDTH = 16;
    private static final int OP_MODIFIER_ROUNDED_CLIP_RECT = 54;
    private static final int OP_MODIFIER_CLICK = 59;
    private static final int OP_MODIFIER_HEIGHT = 67;
    private static final int OP_DATA_BITMAP = 101;
    private static final int OP_MODIFIER_BORDER = 107;
    private static final int OP_TOUCH_EXPRESSION = 157;
    private static final int OP_LAYOUT_ROOT = 200;
    private static final int OP_LAYOUT_CONTENT = 201;
    private static final int OP_LAYOUT_BOX = 202;
    private static final int OP_LAYOUT_ROW = 203;
    private static final int OP_LAYOUT_COLUMN = 204;
    private static final int OP_HOST_ACTION = 209;
    private static final int OP_CONTAINER_END = 214;
    private static final int OP_MODIFIER_SCROLL = 226;
    private static final int OP_LAYOUT_IMAGE = 234;

    // DimensionModifierOperation.Type ordinals
    private static final int DIM_FILL = 1;
    private static final int DIM_WEIGHT = 3;
    private static final int DIM_FILL_PARENT_MAX_WIDTH = 7;
    private static final int DIM_FILL_PARENT_MAX_HEIGHT = 8;

    // Box/Row/Column alignment constants
    private static final int ALIGN_START = 1;
    private static final int ALIGN_TOP = 4;

    // ImageScaling & ShapeType constants
    private static final int IMAGE_SCALE_FILL_BOUNDS = 6;
    private static final int SHAPE_ROUNDED_RECTANGLE = 2;

    // TouchExpression & RemoteContext variable IDs
    private static final int TOUCH_STOP_ENDS = 2;
    private static final int ID_TOUCH_POS_Y = 14;
    private static final int RPN_OP_MUL = 0x310_000 + 3;

    private static final int VAR_SCROLL_POS = 42;
    private static final int VAR_SCROLL_MAX = 43;
    private static final int VAR_NOTCH_MAX = 44;

    // Bitmap IDs
    private static final int BMP_SHELL_BG = 1;
    private static final int BMP_PAGE_TASKS = 2;
    private static final int BMP_PAGE_REPORT = 3;

    // Header magic number & property keys (RemoteCompose v1.1 / API level 7)
    private static final int HEADER_MAGIC_NUMBER = 0x048C0000;
    private static final short HDR_DOC_WIDTH = 5;
    private static final short HDR_DOC_HEIGHT = 6;
    private static final short HDR_FEATURE_MEASURE_VERSION = 17;
    private static final short HDR_FEATURE_TOUCH_VERSION = 18;
    private static final short HDR_FEATURE_CLICK_VERSION = 26;
    private static final short HDR_DOC_DENSITY_BEHAVIOR = 27;

    private static volatile Boolean sSupported;
    private static Constructor<?> sBuilderCtor;
    private static Method sBuilderBuildMethod;
    private static Constructor<RemoteViews> sRemoteViewsDrawInstCtor;

    private SmartTaskRemoteComposePager() {}

    static boolean isSupported() {
        if (Build.VERSION.SDK_INT < 36) {
            return false;
        }
        Boolean cached = sSupported;
        if (cached != null) {
            return cached;
        }
        synchronized (SmartTaskRemoteComposePager.class) {
            if (sSupported != null) {
                return sSupported;
            }
            try {
                Class<?> drawInstCls =
                        Class.forName("android.widget.RemoteViews$DrawInstructions");
                Class<?> builderCls =
                        Class.forName("android.widget.RemoteViews$DrawInstructions$Builder");
                Method versionMethod = drawInstCls.getMethod("getSupportedVersion");
                Object verObj = versionMethod.invoke(null);
                long supportedVer = (verObj instanceof Number) ? ((Number) verObj).longValue() : 0L;
                if (supportedVer < 7L) {
                    sSupported = false;
                    return false;
                }
                sBuilderCtor = builderCls.getConstructor(List.class);
                sBuilderBuildMethod = builderCls.getMethod("build");
                sRemoteViewsDrawInstCtor = RemoteViews.class.getConstructor(drawInstCls);
                sSupported = true;
            } catch (Throwable t) {
                Log.w(TAG, "DrawInstructions not available, falling back to XML RemoteViews", t);
                sSupported = false;
            }
            return sSupported;
        }
    }

    static RemoteViews tryBuildPagerRemoteViews(
            Context context,
            float widthDp,
            float heightDp,
            RemoteViews shellBgRv,
            RemoteViews tasksPageRv,
            RemoteViews reportPageRv,
            PendingIntent openTasksIntent,
            PendingIntent openAddTaskIntent,
            PendingIntent openAnalyticsIntent
    ) {
        if (!isSupported()) {
            return null;
        }
        try {
            DisplayMetrics dm = context.getResources().getDisplayMetrics();
            float density = dm.density > 0f ? dm.density : 2.5f;

            int rawWidthPx = Math.max(180, Math.round(widthDp * density));
            int rawHeightPx = Math.max(180, Math.round(heightDp * density));

            // Keep pixel area bounded so lossless PNG payloads remain ~35-70 KB in Binder
            float maxPixelsPerPage = 860f * 860f;
            float area = (float) rawWidthPx * (float) rawHeightPx;
            float renderScale = area > maxPixelsPerPage
                    ? (float) Math.sqrt(maxPixelsPerPage / area)
                    : 1.0f;

            int widthPx = Math.max(160, Math.round(rawWidthPx * renderScale));
            int heightPx = Math.max(160, Math.round(rawHeightPx * renderScale));

            Context themedContext = createScaledThemedContext(context, density * renderScale);
            FrameLayout hostContainer = new FrameLayout(themedContext);

            // 1. Render stationary widget surface + subtle watermark
            View shellBgView = shellBgRv.apply(themedContext, hostContainer);
            byte[] shellBgPng = renderViewToPng(shellBgView, widthPx, heightPx);

            // 2. Render Page 0 (Today's Tasks) + measure exact (+) Quick-Add hit bounds
            View tasksView = tasksPageRv.apply(themedContext, hostContainer);
            measureAndLayout(tasksView, widthPx, heightPx);
            RectF addHitRect = extractExpandedHitRect(
                    tasksView,
                    R.id.btn_quick_add,
                    widthPx,
                    heightPx,
                    38f * density * renderScale
            );
            byte[] tasksPng = captureLaidOutViewToPng(tasksView, widthPx, heightPx);

            // 3. Render Page 1 (Productivity Report & Gemini AI)
            View reportView = reportPageRv.apply(themedContext, hostContainer);
            byte[] reportPng = renderViewToPng(reportView, widthPx, heightPx);

            // Outer card corner radius & border run in real screen pixels (DENSITY_BEHAVIOR_PIXELS)
            float cornerRadiusPx = context.getResources()
                    .getDimension(R.dimen.widget_bg_radius);
            float borderWidthPx = Math.max(1f, 1f * density);
            int borderColor = getBorderColor(themedContext);

            byte[] docBytes = encodePagerDocument(
                    rawWidthPx,
                    rawHeightPx,
                    widthPx,
                    heightPx,
                    cornerRadiusPx,
                    borderWidthPx,
                    borderColor,
                    shellBgPng,
                    tasksPng,
                    reportPng,
                    addHitRect
            );

            Object builder = sBuilderCtor.newInstance(Collections.singletonList(docBytes));
            Object drawInstructions = sBuilderBuildMethod.invoke(builder);
            RemoteViews rv = sRemoteViewsDrawInstCtor.newInstance(drawInstructions);

            rv.setOnClickPendingIntent(ACTION_ID_OPEN_TASKS, openTasksIntent);
            rv.setOnClickPendingIntent(ACTION_ID_OPEN_ADD_TASK, openAddTaskIntent);
            rv.setOnClickPendingIntent(ACTION_ID_OPEN_ANALYTICS, openAnalyticsIntent);
            return rv;
        } catch (Throwable t) {
            Log.e(TAG, "Failed to build RemoteCompose pager, falling back to XML", t);
            return null;
        }
    }

    private static Context createScaledThemedContext(Context base, float targetDensity) {
        android.content.res.Configuration config =
                new android.content.res.Configuration(base.getResources().getConfiguration());
        int targetDpi = Math.max(120, Math.round(targetDensity * DisplayMetrics.DENSITY_DEFAULT));
        config.densityDpi = targetDpi;
        Context configContext = base.createConfigurationContext(config);
        return new ContextThemeWrapper(
                configContext,
                android.R.style.Theme_DeviceDefault_DayNight
        );
    }

    @SuppressWarnings("deprecation")
    private static int getBorderColor(Context themedContext) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            return themedContext.getColor(R.color.widget_border);
        }
        return themedContext.getResources().getColor(R.color.widget_border);
    }

    private static void measureAndLayout(View view, int widthPx, int heightPx) {
        int wSpec = View.MeasureSpec.makeMeasureSpec(widthPx, View.MeasureSpec.EXACTLY);
        int hSpec = View.MeasureSpec.makeMeasureSpec(heightPx, View.MeasureSpec.EXACTLY);
        view.measure(wSpec, hSpec);
        view.layout(0, 0, widthPx, heightPx);
    }

    private static byte[] renderViewToPng(View view, int widthPx, int heightPx) {
        measureAndLayout(view, widthPx, heightPx);
        return captureLaidOutViewToPng(view, widthPx, heightPx);
    }

    private static byte[] captureLaidOutViewToPng(View view, int widthPx, int heightPx) {
        Bitmap bitmap = Bitmap.createBitmap(widthPx, heightPx, Bitmap.Config.ARGB_8888);
        try {
            Canvas canvas = new Canvas(bitmap);
            view.draw(canvas);
            ByteArrayOutputStream pngOut = new ByteArrayOutputStream(24 * 1024);
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, pngOut);
            return pngOut.toByteArray();
        } finally {
            bitmap.recycle();
        }
    }

    private static RectF extractExpandedHitRect(
            View rootView,
            int targetViewId,
            int rootWidthPx,
            int rootHeightPx,
            float minTouchTargetPx
    ) {
        View target = rootView.findViewById(targetViewId);
        if (target == null || target.getVisibility() != View.VISIBLE) {
            return null;
        }
        int w = target.getWidth();
        int h = target.getHeight();
        if (w <= 0 || h <= 0) {
            return null;
        }

        float left = 0f;
        float top = 0f;
        View cur = target;
        while (cur != null && cur != rootView) {
            left += cur.getLeft();
            top += cur.getTop();
            Object parent = cur.getParent();
            cur = (parent instanceof View) ? (View) parent : null;
        }
        float right = left + w;
        float bottom = top + h;

        // Expand small (+) icon buttons to comfortable ~38dp touch target without leaving bounds
        if ((right - left) < minTouchTargetPx) {
            float extra = (minTouchTargetPx - (right - left)) * 0.5f;
            left -= extra;
            right += extra;
        }
        if ((bottom - top) < minTouchTargetPx) {
            float extra = (minTouchTargetPx - (bottom - top)) * 0.5f;
            top -= extra;
            bottom += extra;
        }

        left = Math.max(0f, Math.min(rootWidthPx - 4f, left));
        top = Math.max(0f, Math.min(rootHeightPx - 4f, top));
        right = Math.max(left + 4f, Math.min((float) rootWidthPx, right));
        bottom = Math.max(top + 4f, Math.min((float) rootHeightPx, bottom));
        return new RectF(left, top, right, bottom);
    }

    private static byte[] encodePagerDocument(
            int docWidthPx,
            int docHeightPx,
            int bmpWidthPx,
            int bmpHeightPx,
            float cornerRadiusPx,
            float borderWidthPx,
            int borderColor,
            byte[] shellBgPng,
            byte[] tasksPng,
            byte[] reportPng,
            RectF addHitRect
    ) throws IOException {
        int estSize = shellBgPng.length + tasksPng.length + reportPng.length + 2048;
        ByteArrayOutputStream baos = new ByteArrayOutputStream(estSize);
        DataOutputStream out = new DataOutputStream(baos);

        // 1. HEADER (v1.1.0 with MAGIC_NUMBER property map -> enables measure_v1_1_0 + FIX_TOUCH_EVENT)
        out.writeByte(OP_HEADER);
        out.writeInt(1 | HEADER_MAGIC_NUMBER); // major = 1 + protocol magic
        out.writeInt(1);                       // minor = 1 (API level 7)
        out.writeInt(0);                       // patch = 0
        out.writeInt(6);                       // 6 header properties
        writeHeaderIntProp(out, HDR_DOC_WIDTH, docWidthPx);
        writeHeaderIntProp(out, HDR_DOC_HEIGHT, docHeightPx);
        writeHeaderIntProp(out, HDR_FEATURE_MEASURE_VERSION, 3); // INLINE_EXPRESSION_MEASURE
        writeHeaderIntProp(out, HDR_FEATURE_TOUCH_VERSION, 1);   // FIX_TOUCH_EVENT
        writeHeaderIntProp(out, HDR_FEATURE_CLICK_VERSION, 1);   // Direct single-click
        writeHeaderIntProp(out, HDR_DOC_DENSITY_BEHAVIOR, 1);    // DENSITY_BEHAVIOR_PIXELS

        // 2. BITMAP DATA
        writeBitmapData(out, BMP_SHELL_BG, bmpWidthPx, bmpHeightPx, shellBgPng);
        writeBitmapData(out, BMP_PAGE_TASKS, bmpWidthPx, bmpHeightPx, tasksPng);
        writeBitmapData(out, BMP_PAGE_REPORT, bmpWidthPx, bmpHeightPx, reportPng);

        // 3. ROOT LAYOUT
        out.writeByte(OP_LAYOUT_ROOT);
        out.writeInt(1);

        // Outer unified card BoxLayout (stationary rounded clip + crisp vector 1dp border)
        writeBoxStart(out, 2, ALIGN_START, ALIGN_TOP);
        writeWidthModifier(out, DIM_FILL, Float.NaN);
        writeHeightModifier(out, DIM_FILL, Float.NaN);
        writeRoundedClipRectModifier(out, cornerRadiusPx);
        writeBorderModifier(out, borderWidthPx, cornerRadiusPx, borderColor);

        writeContentStart(out, 3);

        // Child A: Stationary shell surface + watermark
        writeImageComponent(out, 4, BMP_SHELL_BG);

        // Child B: 2D flat vertical sliding pager (ColumnLayout + ScrollModifier + STOP_ENDS)
        writeColumnStart(out, 5, ALIGN_START, ALIGN_TOP, 0f);
        writeWidthModifier(out, DIM_FILL, Float.NaN);
        writeHeightModifier(out, DIM_FILL, Float.NaN);

        // ScrollModifierOperation (VERTICAL = 0) containing TouchExpression(STOP_ENDS = 2)
        out.writeByte(OP_MODIFIER_SCROLL);
        out.writeInt(0); // direction = 0 (VERTICAL)
        writeRawFloat(out, asNan(VAR_SCROLL_POS));
        writeRawFloat(out, asNan(VAR_SCROLL_MAX));
        writeRawFloat(out, asNan(VAR_NOTCH_MAX));

        writeVerticalSnapTouchExpression(out, docHeightPx);
        writeContainerEnd(out); // end ScrollModifierOperation

        writeContentStart(out, 6);

        // Page 0: Today's Tasks (fills 100% of live scroll viewport)
        writeBoxStart(out, 10, ALIGN_START, ALIGN_TOP);
        writeWidthModifier(out, DIM_FILL_PARENT_MAX_WIDTH, 1f);
        writeHeightModifier(out, DIM_FILL_PARENT_MAX_HEIGHT, 1f);
        writeClickActionModifier(out, ACTION_ID_OPEN_TASKS);

        writeContentStart(out, 11);
        writeImageComponent(out, 12, BMP_PAGE_TASKS);
        if (addHitRect != null) {
            writeProportionalHitTargetOverlay(
                    out,
                    addHitRect,
                    (float) bmpWidthPx,
                    (float) bmpHeightPx,
                    ACTION_ID_OPEN_ADD_TASK
            );
        }
        writeContainerEnd(out); // end LayoutContent 11
        writeContainerEnd(out); // end Page 0 BoxLayout 10

        // Page 1: Productivity Report & Gemini AI (fills 100% of live scroll viewport)
        writeBoxStart(out, 30, ALIGN_START, ALIGN_TOP);
        writeWidthModifier(out, DIM_FILL_PARENT_MAX_WIDTH, 1f);
        writeHeightModifier(out, DIM_FILL_PARENT_MAX_HEIGHT, 1f);
        writeClickActionModifier(out, ACTION_ID_OPEN_ANALYTICS);

        writeContentStart(out, 31);
        writeImageComponent(out, 32, BMP_PAGE_REPORT);
        writeContainerEnd(out); // end LayoutContent 31
        writeContainerEnd(out); // end Page 1 BoxLayout 30

        writeContainerEnd(out); // end LayoutContent 6
        writeContainerEnd(out); // end ColumnLayout 5

        writeContainerEnd(out); // end LayoutContent 3
        writeContainerEnd(out); // end Outer BoxLayout 2
        writeContainerEnd(out); // end RootLayoutComponent 1

        out.flush();
        return baos.toByteArray();
    }

    /**
     * Emits a proportional 3x3 weight grid overlay so the (+) Quick-Add button hit area
     * sits at exact {@code [left, top, right, bottom]} and scales seamlessly during resize,
     * while all surrounding area passes taps straight through to Page 0.
     */
    private static void writeProportionalHitTargetOverlay(
            DataOutputStream out,
            RectF rect,
            float pageW,
            float pageH,
            int actionId
    ) throws IOException {
        float topW = Math.max(0f, rect.top / pageH);
        float midH = Math.max(0.02f, rect.height() / pageH);
        float botW = Math.max(0f, (pageH - rect.bottom) / pageH);

        float leftW = Math.max(0f, rect.left / pageW);
        float midW = Math.max(0.02f, rect.width() / pageW);
        float rightW = Math.max(0f, (pageW - rect.right) / pageW);

        writeColumnStart(out, 13, ALIGN_START, ALIGN_TOP, 0f);
        writeWidthModifier(out, DIM_FILL, Float.NaN);
        writeHeightModifier(out, DIM_FILL, Float.NaN);
        writeContentStart(out, 14);

        if (topW > 0.001f) {
            writeBoxStart(out, 15, ALIGN_START, ALIGN_TOP);
            writeWidthModifier(out, DIM_FILL, Float.NaN);
            writeHeightModifier(out, DIM_WEIGHT, topW);
            writeContainerEnd(out);
        }

        writeRowStart(out, 16, ALIGN_START, ALIGN_TOP, 0f);
        writeWidthModifier(out, DIM_FILL, Float.NaN);
        writeHeightModifier(out, DIM_WEIGHT, midH);
        writeContentStart(out, 17);

        if (leftW > 0.001f) {
            writeBoxStart(out, 18, ALIGN_START, ALIGN_TOP);
            writeWidthModifier(out, DIM_WEIGHT, leftW);
            writeHeightModifier(out, DIM_FILL, Float.NaN);
            writeContainerEnd(out);
        }

        // Exact (+) button clickable target
        writeBoxStart(out, 19, ALIGN_START, ALIGN_TOP);
        writeWidthModifier(out, DIM_WEIGHT, midW);
        writeHeightModifier(out, DIM_FILL, Float.NaN);
        writeClickActionModifier(out, actionId);
        writeContainerEnd(out);

        if (rightW > 0.001f) {
            writeBoxStart(out, 20, ALIGN_START, ALIGN_TOP);
            writeWidthModifier(out, DIM_WEIGHT, rightW);
            writeHeightModifier(out, DIM_FILL, Float.NaN);
            writeContainerEnd(out);
        }

        writeContainerEnd(out); // end LayoutContent 17
        writeContainerEnd(out); // end RowLayout 16

        if (botW > 0.001f) {
            writeBoxStart(out, 21, ALIGN_START, ALIGN_TOP);
            writeWidthModifier(out, DIM_FILL, Float.NaN);
            writeHeightModifier(out, DIM_WEIGHT, botW);
            writeContainerEnd(out);
        }

        writeContainerEnd(out); // end LayoutContent 14
        writeContainerEnd(out); // end ColumnLayout 13
    }

    private static void writeVerticalSnapTouchExpression(
            DataOutputStream out,
            int heightPx
    ) throws IOException {
        out.writeByte(OP_TOUCH_EXPRESSION);
        out.writeInt(VAR_SCROLL_POS);         // output variable id
        writeRawFloat(out, 0f);               // initial value = Page 0
        writeRawFloat(out, 0f);               // min = 0
        writeRawFloat(out, asNan(VAR_SCROLL_MAX)); // max = dynamic mMaxScrollY
        writeRawFloat(out, 0f);               // velocityId (unused)
        out.writeInt(0);                      // touchEffects

        // RPN expression: -2.2f * TOUCH_POS_Y => even a light ~23% swipe effortlessly crosses 50% snap
        out.writeInt(3);
        writeRawFloat(out, asNan(ID_TOUCH_POS_Y));
        writeRawFloat(out, -2.2f);
        writeRawFloat(out, asNan(RPN_OP_MUL));

        // stopMode = STOP_ENDS (2), stopSpec len = 0
        out.writeInt((TOUCH_STOP_ENDS << 16));

        // Tuned VelocityEasing spec in pixels for ~220-280ms silky 2D snap glide:
        // [0f (tag), mMaxTime = 2.4f, mMaxAcceleration = 45*H, mMaxVelocity = 3.8*H]
        out.writeInt(4);
        writeRawFloat(out, 0f);
        writeRawFloat(out, 2.4f);
        writeRawFloat(out, Math.max(8000f, heightPx * 45f));
        writeRawFloat(out, Math.max(900f, heightPx * 3.8f));
    }

    private static void writeHeaderIntProp(
            DataOutputStream out,
            short propKey,
            int value
    ) throws IOException {
        // DATA_TYPE_INT = 0 -> tag = propKey | (0 << 10)
        out.writeShort(propKey);
        out.writeShort(4);
        out.writeInt(value);
    }

    private static void writeBitmapData(
            DataOutputStream out,
            int imageId,
            int widthPx,
            int heightPx,
            byte[] pngBytes
    ) throws IOException {
        out.writeByte(OP_DATA_BITMAP);
        out.writeInt(imageId);
        out.writeInt(widthPx);
        out.writeInt(heightPx);
        out.writeInt(pngBytes.length);
        out.write(pngBytes);
    }

    private static void writeBoxStart(
            DataOutputStream out,
            int componentId,
            int horizontalAlign,
            int verticalAlign
    ) throws IOException {
        out.writeByte(OP_LAYOUT_BOX);
        out.writeInt(componentId);
        out.writeInt(-1); // animationId
        out.writeInt(horizontalAlign);
        out.writeInt(verticalAlign);
    }

    private static void writeColumnStart(
            DataOutputStream out,
            int componentId,
            int horizontalAlign,
            int verticalAlign,
            float spacedBy
    ) throws IOException {
        out.writeByte(OP_LAYOUT_COLUMN);
        out.writeInt(componentId);
        out.writeInt(-1);
        out.writeInt(horizontalAlign);
        out.writeInt(verticalAlign);
        writeRawFloat(out, spacedBy);
    }

    private static void writeRowStart(
            DataOutputStream out,
            int componentId,
            int horizontalAlign,
            int verticalAlign,
            float spacedBy
    ) throws IOException {
        out.writeByte(OP_LAYOUT_ROW);
        out.writeInt(componentId);
        out.writeInt(-1);
        out.writeInt(horizontalAlign);
        out.writeInt(verticalAlign);
        writeRawFloat(out, spacedBy);
    }

    private static void writeContentStart(DataOutputStream out, int componentId) throws IOException {
        out.writeByte(OP_LAYOUT_CONTENT);
        out.writeInt(componentId);
    }

    private static void writeImageComponent(
            DataOutputStream out,
            int componentId,
            int bitmapId
    ) throws IOException {
        out.writeByte(OP_LAYOUT_IMAGE);
        out.writeInt(componentId);
        out.writeInt(-1); // animationId
        out.writeInt(bitmapId);
        out.writeInt(IMAGE_SCALE_FILL_BOUNDS);
        writeRawFloat(out, 1f); // alpha
        writeWidthModifier(out, DIM_FILL, Float.NaN);
        writeHeightModifier(out, DIM_FILL, Float.NaN);
        writeContainerEnd(out);
    }

    private static void writeWidthModifier(
            DataOutputStream out,
            int type,
            float value
    ) throws IOException {
        out.writeByte(OP_MODIFIER_WIDTH);
        out.writeInt(type);
        writeRawFloat(out, value);
    }

    private static void writeHeightModifier(
            DataOutputStream out,
            int type,
            float value
    ) throws IOException {
        out.writeByte(OP_MODIFIER_HEIGHT);
        out.writeInt(type);
        writeRawFloat(out, value);
    }

    private static void writeRoundedClipRectModifier(
            DataOutputStream out,
            float radiusPx
    ) throws IOException {
        out.writeByte(OP_MODIFIER_ROUNDED_CLIP_RECT);
        writeRawFloat(out, radiusPx);
        writeRawFloat(out, radiusPx);
        writeRawFloat(out, radiusPx);
        writeRawFloat(out, radiusPx);
    }

    private static void writeBorderModifier(
            DataOutputStream out,
            float borderWidthPx,
            float cornerRadiusPx,
            int argbColor
    ) throws IOException {
        float a = Color.alpha(argbColor) / 255f;
        float r = Color.red(argbColor) / 255f;
        float g = Color.green(argbColor) / 255f;
        float b = Color.blue(argbColor) / 255f;

        out.writeByte(OP_MODIFIER_BORDER);
        out.writeInt(0); // flags = static RGBA
        out.writeInt(0); // colorId
        out.writeInt(0); // reserve1
        out.writeInt(0); // reserve2
        writeRawFloat(out, borderWidthPx);
        writeRawFloat(out, cornerRadiusPx);
        writeRawFloat(out, r);
        writeRawFloat(out, g);
        writeRawFloat(out, b);
        writeRawFloat(out, a);
        out.writeInt(SHAPE_ROUNDED_RECTANGLE);
    }

    private static void writeClickActionModifier(
            DataOutputStream out,
            int hostActionId
    ) throws IOException {
        out.writeByte(OP_MODIFIER_CLICK);
        out.writeByte(OP_HOST_ACTION);
        out.writeInt(hostActionId);
        writeContainerEnd(out);
    }

    private static void writeContainerEnd(DataOutputStream out) throws IOException {
        out.writeByte(OP_CONTAINER_END);
    }

    /**
     * Preserves exact IEEE-754 NaN payload bits (DataOutputStream.writeFloat uses floatToIntBits,
     * which canonicalizes NaNs and would erase RemoteCompose variable IDs!).
     */
    private static void writeRawFloat(DataOutputStream out, float value) throws IOException {
        out.writeInt(Float.floatToRawIntBits(value));
    }

    private static float asNan(int id) {
        return Float.intBitsToFloat(id | -0x800000);
    }
}
