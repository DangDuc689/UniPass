import 'package:material_ui/material_ui.dart';

import '../logic/explore_formatters.dart';
import '../logic/explore_query_engine.dart';
import '../models/explore_models.dart';

const _brandPrimary = Color(0xFF006B58);
const _mintFill = Color(0xFFE6F8F3);
const _mintChipFill = Color(0xFFDCF9F1);
const _chipBorder = Color(0xFFD5DFDC);

/// Mở bottom sheet Bộ lọc & Sắp xếp theo thiết kế màn 03.
/// Trả về [ExploreFilter] mới khi người dùng bấm áp dụng, hoặc `null` khi đóng.
Future<ExploreFilter?> showExploreFilterSheet({
  required BuildContext context,
  required ExploreFilter initialFilter,
  required List<ExploreCategory> categories,
  required List<ExploreListing> availableListings,
}) {
  return showModalBottomSheet<ExploreFilter>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      return _ExploreFilterSheetContent(
        initialFilter: initialFilter,
        categories: categories,
        availableListings: availableListings,
      );
    },
  );
}

class _ExploreFilterSheetContent extends StatefulWidget {
  const _ExploreFilterSheetContent({
    required this.initialFilter,
    required this.categories,
    required this.availableListings,
  });

  final ExploreFilter initialFilter;
  final List<ExploreCategory> categories;
  final List<ExploreListing> availableListings;

  @override
  State<_ExploreFilterSheetContent> createState() =>
      _ExploreFilterSheetContentState();
}

class _ExploreFilterSheetContentState
    extends State<_ExploreFilterSheetContent> {
  late final TextEditingController _minPriceController;
  late final TextEditingController _maxPriceController;

  String? _selectedCategoryId;
  late ExploreSortOrder _selectedSortOrder;
  late ExplorePriceRangeValidation _priceValidation;

  bool get _isFreeTab => widget.initialFilter.onlyFree;

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = widget.initialFilter.categoryId;
    _selectedSortOrder = _isFreeTab
        ? ExploreSortOrder.newest
        : widget.initialFilter.sortOrder;
    _minPriceController = TextEditingController(
      text: !_isFreeTab && widget.initialFilter.minPrice != null
          ? formatPriceFieldValue(widget.initialFilter.minPrice!)
          : '',
    );
    _maxPriceController = TextEditingController(
      text: !_isFreeTab && widget.initialFilter.maxPrice != null
          ? formatPriceFieldValue(widget.initialFilter.maxPrice!)
          : '',
    );
    _priceValidation = _isFreeTab
        ? const ExplorePriceRangeValidation()
        : validateExplorePriceRange(
            minText: _minPriceController.text,
            maxText: _maxPriceController.text,
          );
  }

  @override
  void dispose() {
    _minPriceController.dispose();
    _maxPriceController.dispose();
    super.dispose();
  }

  void _revalidatePrices() {
    setState(() {
      _priceValidation = validateExplorePriceRange(
        minText: _minPriceController.text,
        maxText: _maxPriceController.text,
      );
    });
  }

  void _resetAll() {
    _minPriceController.clear();
    _maxPriceController.clear();
    setState(() {
      _selectedCategoryId = null;
      _selectedSortOrder = ExploreSortOrder.newest;
      _priceValidation = const ExplorePriceRangeValidation();
    });
  }

  ExploreFilter _buildDraftFilter() {
    return ExploreFilter(
      query: widget.initialFilter.query,
      postType: widget.initialFilter.postType,
      onlyFree: _isFreeTab,
      categoryId: _selectedCategoryId,
      minPrice: _isFreeTab ? null : _priceValidation.minPrice,
      maxPrice: _isFreeTab ? null : _priceValidation.maxPrice,
      sortOrder: _isFreeTab ? ExploreSortOrder.newest : _selectedSortOrder,
    );
  }

  void _apply() {
    if (_isFreeTab) {
      Navigator.of(context).pop(
        ExploreFilter(
          query: widget.initialFilter.query,
          postType: widget.initialFilter.postType,
          onlyFree: true,
          categoryId: _selectedCategoryId,
          sortOrder: ExploreSortOrder.newest,
        ),
      );
      return;
    }

    final validation = validateExplorePriceRange(
      minText: _minPriceController.text,
      maxText: _maxPriceController.text,
    );
    if (!validation.isValid) {
      setState(() => _priceValidation = validation);
      return;
    }

    Navigator.of(context).pop(
      ExploreFilter(
        query: widget.initialFilter.query,
        postType: widget.initialFilter.postType,
        onlyFree: false,
        categoryId: _selectedCategoryId,
        minPrice: validation.minPrice,
        maxPrice: validation.maxPrice,
        sortOrder: _selectedSortOrder,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.88;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;

    final previewCount = _priceValidation.isValid
        ? filterAndSortListings(
            widget.availableListings,
            _buildDraftFilter(),
          ).length
        : null;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D8D6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Bộ lọc',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _resetAll,
                    child: const Text(
                      'Đặt lại',
                      style: TextStyle(
                        color: _brandPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Danh mục',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _CategoryFilterChip(
                          label: 'Tất cả',
                          selected: _selectedCategoryId == null,
                          onTap: () =>
                              setState(() => _selectedCategoryId = null),
                        ),
                        for (final category in widget.categories)
                          _CategoryFilterChip(
                            label: category.label,
                            selected: _selectedCategoryId == category.id,
                            onTap: () => setState(
                              () => _selectedCategoryId = category.id,
                            ),
                          ),
                      ],
                    ),
                    if (!_isFreeTab) ...[
                      const SizedBox(height: 24),
                      Text(
                        'Khoảng giá (đ)',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (largeText)
                        Column(
                          children: [
                            _buildPriceField(
                              fieldKey: const Key('filter_min_price_field'),
                              controller: _minPriceController,
                              hintText: 'Từ',
                              hasError:
                                  _priceValidation.minError != null ||
                                  _priceValidation.rangeError != null,
                            ),
                            const SizedBox(height: 12),
                            _buildPriceField(
                              fieldKey: const Key('filter_max_price_field'),
                              controller: _maxPriceController,
                              hintText: 'Đến',
                              hasError:
                                  _priceValidation.maxError != null ||
                                  _priceValidation.rangeError != null,
                            ),
                          ],
                        )
                      else
                        Row(
                          children: [
                            Expanded(
                              child: _buildPriceField(
                                fieldKey: const Key('filter_min_price_field'),
                                controller: _minPriceController,
                                hintText: 'Từ',
                                hasError:
                                    _priceValidation.minError != null ||
                                    _priceValidation.rangeError != null,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildPriceField(
                                fieldKey: const Key('filter_max_price_field'),
                                controller: _maxPriceController,
                                hintText: 'Đến',
                                hasError:
                                    _priceValidation.maxError != null ||
                                    _priceValidation.rangeError != null,
                              ),
                            ),
                          ],
                        ),
                      if (_priceValidation.primaryError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _priceValidation.primaryError!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.error,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Text(
                        'Sắp xếp',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (
                        var i = 0;
                        i < ExploreSortOrder.values.length;
                        i++
                      ) ...[
                        if (i > 0)
                          const Divider(height: 1, color: Color(0xFFE7EEEC)),
                        _SortOptionRow(
                          label: ExploreSortOrder.values[i].label,
                          selected:
                              _selectedSortOrder == ExploreSortOrder.values[i],
                          onTap: () => setState(
                            () =>
                                _selectedSortOrder = ExploreSortOrder.values[i],
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE7EEEC)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: FilledButton(
                key: const Key('filter_apply_button'),
                onPressed: _priceValidation.isValid ? _apply : null,
                style: FilledButton.styleFrom(
                  backgroundColor: _brandPrimary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  previewCount != null
                      ? 'Xem $previewCount kết quả'
                      : 'Áp dụng bộ lọc',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPriceField({
    required Key fieldKey,
    required TextEditingController controller,
    required String hintText,
    required bool hasError,
  }) {
    final errorColor = Theme.of(context).colorScheme.error;
    return TextField(
      key: fieldKey,
      controller: controller,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      onChanged: (_) => _revalidatePrices(),
      decoration: InputDecoration(
        hintText: hintText,
        filled: true,
        fillColor: _mintFill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: hasError ? errorColor : const Color(0xFFCDE9E0),
            width: hasError ? 1.5 : 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: hasError ? errorColor : _brandPrimary,
            width: 1.5,
          ),
        ),
      ),
    );
  }
}

class _CategoryFilterChip extends StatelessWidget {
  const _CategoryFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? _mintChipFill : Colors.white,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? _brandPrimary : _chipBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: selected ? _brandPrimary : const Color(0xFF1F2A28),
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SortOptionRow extends StatelessWidget {
  const _SortOptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? _brandPrimary : Colors.transparent,
                    border: Border.all(
                      color: selected ? _brandPrimary : const Color(0xFF9AA7A4),
                      width: 2,
                    ),
                  ),
                  child: selected
                      ? Center(
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                            ),
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
