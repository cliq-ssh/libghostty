import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

/// Builds the touch edit menu of a [TerminalView].
typedef TerminalContextMenuBuilder = Widget Function(
  BuildContext context,
  TextSelectionToolbarAnchors anchors,
  List<ContextMenuButtonItem> buttonItems,
);

@internal
final class const TerminalContextMenuActions({
  required final ValueGetter<bool> hasSelection,
  required final ValueGetter<bool> inputAttached,
  required final VoidCallback copy,
  required final VoidCallback paste,
  required final VoidCallback selectAll,
  required final VoidCallback armPaste,
  required final void Function({bool deferred}) disarmPaste,
});

@internal
final class TerminalContextMenu(final TerminalContextMenuActions _actions) {
  static TerminalContextMenu? _visible;

  TerminalContextMenuBuilder? builder;
  var useSystemMenu = true;
  final _menu = ContextMenuController();
  SystemContextMenuController? _system;
  var _systemShown = false;
  var _generation = 0;

  bool get enabled => builder != null;

  void dispose() {
    hide();
    _system?.dispose();
    _system = null;
  }

  void selectAll() => _actions.selectAll();

  void hide() {
    _generation++;
    if (_menu.isShown) _menu.remove();
    if (_systemShown) {
      _systemShown = false;
      unawaited(_system?.hide());
      _actions.disarmPaste();
    }
    if (identical(_visible, this)) _visible = null;
  }

  Future<void> show(
    BuildContext context, {
    required Rect target,
    required VoidCallback onSelectAll,
  }) async {
    final builder = this.builder;
    if (builder == null) return;
    if (!identical(_visible, this)) _visible?.hide();
    hide();
    _visible = this;
    final generation = _generation;
    final hasSelection = _actions.hasSelection();

    if (useSystemMenu &&
        _actions.inputAttached() &&
        (MediaQuery.maybeSupportsShowingSystemContextMenu(context) ?? false)) {
      final labels =
          Localizations.of<WidgetsLocalizations>(
            context,
            WidgetsLocalizations,
          ) ??
          const DefaultWidgetsLocalizations();
      final system = _system ??= SystemContextMenuController(
        onSystemHide: _handleSystemHide,
      );
      _systemShown = true;
      _actions.armPaste();
      await system.showWithItems(target, [
        if (hasSelection)
          IOSSystemContextMenuItemDataCustom(
            title: labels.copyButtonLabel,
            onPressed: _actions.copy,
          ),
        const IOSSystemContextMenuItemDataPaste(),
        IOSSystemContextMenuItemDataCustom(
          title: labels.selectAllButtonLabel,
          onPressed: onSelectAll,
        ),
      ]);
      return;
    }

    final canPaste = await Clipboard.hasStrings();
    if (!context.mounted || generation != _generation) return;
    final items = [
      if (hasSelection)
        ContextMenuButtonItem(
          type: .copy,
          onPressed: () {
            hide();
            _actions.copy();
          },
        ),
      if (canPaste)
        ContextMenuButtonItem(
          type: .paste,
          onPressed: () {
            hide();
            _actions.paste();
          },
        ),
      ContextMenuButtonItem(
        type: .selectAll,
        onPressed: () {
          hide();
          onSelectAll();
        },
      ),
    ];
    final anchors = TextSelectionToolbarAnchors(
      primaryAnchor: target.topCenter,
      secondaryAnchor: target.bottomCenter,
    );
    _menu.show(
      context: context,
      contextMenuBuilder: (context) => builder(context, anchors, items),
    );
  }

  void _handleSystemHide() {
    _systemShown = false;
    _actions.disarmPaste(deferred: true);
    if (identical(_visible, this)) _visible = null;
  }
}
