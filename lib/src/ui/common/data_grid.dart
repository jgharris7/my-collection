import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// How a click changes which rows are selected.
enum RowClick { only, toggle, range }

class GridColumn {
  const GridColumn({required this.label, required this.width});

  final String label;
  final double width;
}

/// A table that scrolls both ways and builds only the rows in view.
///
/// Click a header to sort, drag its right edge to resize, click a row to
/// select it, and double-click to open it. Sorting is done by the owner.
///
/// With [isMarked] several rows can be selected: Ctrl-click (Command on a Mac)
/// or the checkbox adds a row, and Shift-click a range.
class DataGrid extends StatefulWidget {
  const DataGrid({
    super.key,
    required this.columns,
    required this.rowCount,
    required this.cellText,
    required this.sortColumn,
    required this.ascending,
    required this.onSort,
    this.cellBuilder,
    this.selectedRow,
    this.onSelect,
    this.isMarked,
    this.onOpen,
  });

  final List<GridColumn> columns;
  final int rowCount;
  final String Function(int row, int column) cellText;

  /// Replaces the text of a cell; return null to show the text.
  final Widget? Function(int row, int column)? cellBuilder;
  final int sortColumn;
  final bool ascending;
  final ValueChanged<int> onSort;
  final int? selectedRow;
  final void Function(int row, RowClick click)? onSelect;

  /// Whether a row is among the selected ones. If null, only one row can be
  /// selected.
  final bool Function(int row)? isMarked;
  final ValueChanged<int>? onOpen;

  static const rowHeight = 28.0;
  static const headerHeight = 34.0;
  static const _numberWidth = 56.0;
  static const _checkboxWidth = 30.0;

  double get _gutterWidth =>
      _numberWidth + (isMarked == null ? 0 : _checkboxWidth);

  @override
  State<DataGrid> createState() => _DataGridState();
}

class _DataGridState extends State<DataGrid> {
  final _horizontal = ScrollController();
  final _vertical = ScrollController();
  late var _widths = _defaultWidths();

  List<double> _defaultWidths() => [
    for (final column in widget.columns) column.width,
  ];

  @override
  void didUpdateWidget(DataGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A field was hidden or shown.
    if (widget.columns.length != oldWidget.columns.length) {
      _widths = _defaultWidths();
    }
    final row = widget.selectedRow;
    if (row != null && row != oldWidget.selectedRow) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(row));
    }
  }

  void _reveal(int row) {
    if (!mounted || !_vertical.hasClients) return;
    final position = _vertical.position;
    final top = row * DataGrid.rowHeight;
    final bottom = top + DataGrid.rowHeight;
    if (top < position.pixels) {
      _vertical.jumpTo(top.clamp(0, position.maxScrollExtent));
    } else if (bottom > position.pixels + position.viewportDimension) {
      _vertical.jumpTo(
        (bottom - position.viewportDimension).clamp(
          0,
          position.maxScrollExtent,
        ),
      );
    }
  }

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final content = _widths.fold(widget._gutterWidth, (a, b) => a + b);
      final width = content > constraints.maxWidth
          ? content
          : constraints.maxWidth;
      return Scrollbar(
        controller: _vertical,
        thumbVisibility: true,
        notificationPredicate: (notification) => notification.depth == 1,
        child: Scrollbar(
          controller: _horizontal,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _horizontal,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              child: Column(
                children: [
                  _header(context),
                  Expanded(
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context)
                          .copyWith(scrollbars: false),
                      child: ListView.builder(
                        controller: _vertical,
                        // Room for the horizontal scrollbar.
                        padding: const EdgeInsets.only(bottom: 14),
                        itemExtent: DataGrid.rowHeight,
                        itemCount: widget.rowCount,
                        itemBuilder: _row,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: DataGrid.headerHeight,
      color: theme.colorScheme.surfaceContainerHigh,
      child: Row(
        children: [
          SizedBox(width: widget._gutterWidth),
          for (final (index, column) in widget.columns.indexed)
            SizedBox(
              width: _widths[index],
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => widget.onSort(index),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                column.label,
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                                style: theme.textTheme.labelLarge,
                              ),
                            ),
                            if (index == widget.sortColumn)
                              Icon(
                                widget.ascending
                                    ? Icons.arrow_upward
                                    : Icons.arrow_downward,
                                size: 14,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  MouseRegion(
                    cursor: SystemMouseCursors.resizeColumn,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      dragStartBehavior: DragStartBehavior.down,
                      onHorizontalDragUpdate: (details) => setState(() {
                        _widths[index] = (_widths[index] + details.delta.dx)
                            .clamp(40.0, 800.0);
                      }),
                      child: SizedBox(
                        width: 7,
                        child: VerticalDivider(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  RowClick get _click {
    final keyboard = HardwareKeyboard.instance;
    if (widget.isMarked == null) return RowClick.only;
    if (keyboard.isShiftPressed) return RowClick.range;
    return keyboard.isControlPressed || keyboard.isMetaPressed
        ? RowClick.toggle
        : RowClick.only;
  }

  Widget _row(BuildContext context, int row) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final border = BorderSide(color: colors.outlineVariant, width: 0.5);
    final marked = widget.isMarked?.call(row) ?? row == widget.selectedRow;
    return Container(
      color: marked
          ? colors.primaryContainer
          : row.isOdd
          ? colors.surfaceContainerLow
          : colors.surface,
      child: Row(
        children: [
          if (widget.isMarked != null)
            SizedBox(
              width: DataGrid._checkboxWidth,
              child: Checkbox(
                visualDensity: VisualDensity.compact,
                value: marked,
                semanticLabel: 'Select row ${row + 1}',
                onChanged: (_) => widget.onSelect?.call(
                  row,
                  _click == RowClick.range ? RowClick.range : RowClick.toggle,
                ),
              ),
            ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: widget.onOpen == null
                  ? null
                  : () => widget.onOpen!(row),
              // A listener selects at once; a tap would wait to rule out a
              // double-click.
              child: Listener(
                onPointerDown: (_) => widget.onSelect?.call(row, _click),
                child: Row(children: _cells(row, theme, border)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _cells(int row, ThemeData theme, BorderSide border) => [
    Container(
      width: DataGrid._numberWidth,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.centerRight,
      child: Text('${row + 1}', style: theme.textTheme.labelSmall),
    ),
    for (var column = 0; column < widget.columns.length; column++)
      Container(
        width: _widths[column],
        height: DataGrid.rowHeight,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          border: Border(left: border, bottom: border),
        ),
        child:
            widget.cellBuilder?.call(row, column) ??
            Text(
              // One line only, however long the notes are.
              widget.cellText(row, column).replaceAll('\n', ' '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
      ),
  ];
}
