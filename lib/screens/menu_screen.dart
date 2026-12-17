import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/menu_provider.dart';
import '../widgets/menu_item_card.dart';
import '../utils/menu_icons.dart';

class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<MenuProvider>(
      builder: (context, menuProvider, child) {
        final categories = menuProvider.categories;
        if (categories.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        return _MenuContent(categories: categories, menuProvider: menuProvider);
      },
    );
  }
}

class _MenuContent extends StatefulWidget {
  final List<String> categories;
  final MenuProvider menuProvider;

  const _MenuContent({required this.categories, required this.menuProvider});

  @override
  State<_MenuContent> createState() => _MenuContentState();
}

class _MenuContentState extends State<_MenuContent> {
  String _selectedCategory = '';

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.categories.isNotEmpty ? widget.categories.first : '';
  }

  @override
  void didUpdateWidget(_MenuContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.categories.contains(_selectedCategory)) {
      _selectedCategory = widget.categories.isNotEmpty ? widget.categories.first : '';
    }
  }

  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 900;
    final cs = Theme.of(context).colorScheme;
    final q = _query.trim().toLowerCase();
    // Searching looks across every category.
    final items = q.isEmpty
        ? widget.menuProvider.itemsByCategory(_selectedCategory)
        : widget.menuProvider.items
            .where((i) => i.name.toLowerCase().contains(q))
            .toList();

    if (isWide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  // A chip never gets wider than the space it has, so a long
                  // category name is cut with "…" instead of overflowing.
                  child: LayoutBuilder(
                    builder: (context, box) => Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final cat in widget.categories)
                          _CategoryChip(
                            label: cat,
                            count: widget.menuProvider.itemsByCategory(cat).length,
                            selected: q.isEmpty && cat == _selectedCategory,
                            maxWidth: box.maxWidth,
                            onTap: () => setState(() {
                              _selectedCategory = cat;
                              _search.clear();
                              _query = '';
                            }),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  // Narrower on small windows so the chips keep their room.
                  width: MediaQuery.sizeOf(context).width < 1100 ? 180 : 240,
                  child: TextField(
                    key: const Key('menuSearch'),
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Search menu',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              tooltip: 'Clear search',
                              onPressed: () => setState(() {
                                _search.clear();
                                _query = '';
                              }),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(q.isEmpty ? Icons.restaurant_menu : Icons.search_off,
                            size: 44, color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
                        const SizedBox(height: 12),
                        Text(q.isEmpty ? 'No items in this category yet' : 'Nothing matches "$_query"',
                            style: GoogleFonts.outfit(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant)),
                      ],
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 220,
                      mainAxisExtent: 190,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      return MenuItemCard(item: items[index], gridMode: true);
                    },
                  ),
          ),
        ],
      );
    }

    // Narrow: tabbed list (phone/tablet)
    return DefaultTabController(
      length: widget.categories.length,
      child: Column(
        children: [
          TabBar(
            isScrollable: true,
            tabs: widget.categories.map((c) => Tab(text: c)).toList(),
          ),
          Expanded(
            child: TabBarView(
              children: widget.categories.map((category) {
                final catItems =
                    widget.menuProvider.itemsByCategory(category);
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: catItems.length,
                  itemBuilder: (context, index) {
                    return MenuItemCard(item: catItems[index]);
                  },
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.maxWidth = double.infinity,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hue = categoryColor(label);
    const onHue = Color(0xFF1A1208);
    final fg = selected ? onHue : cs.onSurface;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
      side: BorderSide(color: selected ? hue : cs.outlineVariant),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          if (selected)
            BoxShadow(color: hue.withValues(alpha: 0.35), blurRadius: 14, spreadRadius: -2),
        ],
      ),
      child: Material(
        color: selected ? hue : cs.surfaceContainerLow,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!selected) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: hue, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: fg))),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.black.withValues(alpha: 0.14)
                        : cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('$count',
                      style: GoogleFonts.inter(
                          fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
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
