import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';

import '../controller/terminal_controller.dart';

/// Clear terminal screen and scrollback.
final class const ClearIntent() extends Intent;

/// Copy the current terminal selection.
final class const CopyIntent() extends Intent;

/// Paste clipboard content into the terminal.
final class const PasteIntent() extends Intent;

/// Select all terminal content.
final class const SelectAllIntent() extends Intent;

/// Platform-adaptive default shortcut bindings for terminal actions.
@internal
abstract final class DefaultShortcuts() {
  static Map<ShortcutActivator, Intent> defaultsFor([
    TargetPlatform? platform,
  ]) {
    return switch (platform ?? defaultTargetPlatform) {
      TargetPlatform.macOS || TargetPlatform.iOS => {
        const SingleActivator(.keyC, meta: true): const CopyIntent(),
        const SingleActivator(.keyV, meta: true): const PasteIntent(),
        const SingleActivator(.keyA, meta: true): const SelectAllIntent(),
        const SingleActivator(.keyK, meta: true): const ClearIntent(),
      },
      TargetPlatform.linux || TargetPlatform.fuchsia => {
        const SingleActivator(.keyC, control: true, shift: true):
            const CopyIntent(),
        const SingleActivator(.keyV, control: true, shift: true):
            const PasteIntent(),
        const SingleActivator(.keyA, control: true, shift: true):
            const SelectAllIntent(),
        const SingleActivator(.keyK, control: true, shift: true):
            const ClearIntent(),
      },
      TargetPlatform.windows || TargetPlatform.android => {
        const SingleActivator(.keyC, control: true): const CopyIntent(),
        const SingleActivator(.keyV, control: true): const PasteIntent(),
        const SingleActivator(.keyA, control: true): const SelectAllIntent(),
        const SingleActivator(.keyK, control: true): const ClearIntent(),
      },
    };
  }
}

/// Wraps [child] with platform-adaptive terminal shortcuts and actions.
///
/// Copy is only enabled when the controller has an active selection.
/// On platforms where the copy shortcut conflicts with a terminal control
/// sequence (e.g. Ctrl+C on Windows), the key event propagates to the
/// terminal when no selection is present.
///
/// ```dart
/// ShortcutScope(
///   controller: controller,
///   onPaste: handlePaste,
///   child: terminalContent,
/// )
/// ```
@internal
final class const ShortcutScope({
  super.key,
  required final Widget child,
  required final TerminalController controller,
  final VoidCallback? onPaste,

  /// Whether the select-all shortcut is active.
  final bool enableSelectAll = true,
  final ValueGetter<bool>? onContentInteraction,

  /// Additional shortcut bindings merged over platform defaults.
  ///
  /// Binding a built-in intent removes its default bindings.
  final Map<ShortcutActivator, Intent>? shortcuts,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final rebound = {...?shortcuts?.values.map((intent) => intent.runtimeType)};
    return Shortcuts(
      shortcuts: {
        for (final MapEntry(:key, :value)
            in DefaultShortcuts.defaultsFor().entries)
          if (!rebound.contains(value.runtimeType)) key: value,
        ...?shortcuts,
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          CopyIntent: _ConditionalAction<CopyIntent>(
            isEnabledFn: () => controller.hasSelection,
            onInvokeFn: () {
              if (onContentInteraction?.call() ?? false) return;
              final text = controller.selectedText();
              if (text.isNotEmpty) {
                unawaited(Clipboard.setData(ClipboardData(text: text)));
              }
            },
          ),
          PasteIntent: CallbackAction<PasteIntent>(
            onInvoke: (_) => onPaste?.call(),
          ),
          SelectAllIntent: _ConditionalAction<SelectAllIntent>(
            isEnabledFn: () => enableSelectAll,
            onInvokeFn: () {
              if (onContentInteraction?.call() ?? false) return;
              controller.selectAll();
            },
          ),
          ClearIntent: CallbackAction<ClearIntent>(
            onInvoke: (_) {
              if (onContentInteraction?.call() ?? false) return null;
              controller.clear();
              return null;
            },
          ),
        },
        child: child,
      ),
    );
  }
}

final class _ConditionalAction<T extends Intent>({
  required final ValueGetter<bool> isEnabledFn,
  final VoidCallback? onInvokeFn,
}) extends Action<T> {
  @override
  Object? invoke(T intent) {
    onInvokeFn?.call();
    return null;
  }

  @override
  bool isEnabled(T intent) => isEnabledFn();
}
