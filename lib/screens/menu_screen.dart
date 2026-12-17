import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/menu_provider.dart';
import '../utils/fragrance_theme.dart';
import '../widgets/menu_item_card.dart';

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

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 900;
    final items = widget.menuProvider.itemsByCategory(_selectedCategory);
    final cs = Theme.of(context).colorScheme;

    if (isWide) {
      // Desktop grid layout
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Category filter chips
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: widget.categories.map((cat) {
                final selected = cat == _selectedCategory;
                return InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => setState(() => _selectedCategory = cat),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: selected
                          ? FragranceTheme.buttonGradient
                          : null,
                      color: selected
                          ? null
                          : cs.surfaceContainerHigh.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: selected
                            ? cs.primary
                            : cs.outlineVariant.withValues(alpha: 0.5),
                        width: 1,
                      ),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: FragranceTheme.roseGold
                                    .withValues(alpha: 0.35),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              )
                            ]
                          : null,
                    ),
                    child: Text(
                      cat,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? Colors.white : cs.onSurface,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          // Grid or Empty State
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_awesome_outlined,
                            size: 48, color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
                        const SizedBox(height: 12),
                        Text('No fragrances in this category yet',
                            style: GoogleFonts.outfit(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant)),
                      ],
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(20),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 200,
                      childAspectRatio: 0.78,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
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
