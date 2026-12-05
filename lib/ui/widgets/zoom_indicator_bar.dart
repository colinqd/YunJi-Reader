import 'package:flutter/material.dart';

/// 缩放比例指示条（横向 Slider + 百分比文字）
///
/// 用于阅读器底栏，统一文本格式（zoomLevel）与 PDF/图片格式（pageZoomLevel）的缩放控件。
class ZoomIndicatorBar extends StatelessWidget {
  /// 当前缩放比例
  final double value;

  /// 最小值（文本格式 0.5，PDF/图片 0.5）
  final double min;

  /// 最大值（文本格式 3.0，PDF/图片 5.0）
  final double max;

  /// 缩放变化回调
  final ValueChanged<double> onChanged;

  /// 重置回调（点击百分比文字时触发，通常重置为 1.0）
  final VoidCallback? onReset;

  /// 步长（拖动时的粒度，默认 0.1）
  final double step;

  /// 滑动条宽度（窄屏可调小，避免底栏溢出）
  final double sliderWidth;

  const ZoomIndicatorBar({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.onReset,
    this.step = 0.1,
    this.sliderWidth = 80,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clampedValue = value.clamp(min, max);
    final percent = '${(clampedValue * 100).toInt()}%';

    return Container(
      height: 28,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 缩小按钮
          InkWell(
            onTap: () => onChanged((clampedValue - step).clamp(min, max)),
            borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Icon(Icons.zoom_out, size: 14),
            ),
          ),
          // Slider 指示条
          SizedBox(
            width: sliderWidth,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                activeTrackColor: theme.colorScheme.primary,
                inactiveTrackColor: theme.colorScheme.outline.withValues(alpha: 0.2),
                thumbColor: theme.colorScheme.primary,
              ),
              child: Slider(
                value: clampedValue,
                min: min,
                max: max,
                onChanged: onChanged,
              ),
            ),
          ),
          // 放大按钮
          InkWell(
            onTap: () => onChanged((clampedValue + step).clamp(min, max)),
            borderRadius: const BorderRadius.horizontal(right: Radius.circular(14)),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Icon(Icons.zoom_in, size: 14),
            ),
          ),
          // 百分比文字（点击重置）
          if (onReset != null)
            InkWell(
              onTap: onReset,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  percent,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
