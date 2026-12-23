import '../widgets/closing_report_dialog.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/order_options.dart';
import '../providers/receipt_provider.dart';
import '../providers/settings_provider.dart';
import 'receipt_screen.dart';

class HistoryScreen extends StatefulWidget {
  final String restaurantName;

  const HistoryScreen({super.key, this.restaurantName = 'QuickBill'});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _searchController = TextEditingController();

  String get restaurantName => widget.restaurantName;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ReceiptProvider>().openHistory().catchError(
          (Object e) => debugPrint('Refreshing history failed: $e'));
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Picking a day ends any search, so the list, header and totals agree.
  void _viewDate(ReceiptProvider provider, DateTime date) {
    _searchController.clear();
    provider.viewDate(date);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currencySymbol = context.watch<SettingsProvider>().currencySymbol;

    return Consumer<ReceiptProvider>(
      builder: (context, provider, child) {
        final receipts = provider.isSearching ? provider.searchResults : provider.receipts;
        final summary = provider.todaySummary;
        final viewingDate = provider.viewingDate;
        
        final isToday = viewingDate.year == DateTime.now().year &&
            viewingDate.month == DateTime.now().month &&
            viewingDate.day == DateTime.now().day;
            
        final dateLabel = isToday ? 'Today' : DateFormat('MMM dd, yyyy').format(viewingDate);

        return Column(
          children: [
            // Header with Date Navigation and Summary
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                border: Border(bottom: BorderSide(color: cs.outlineVariant)),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left),
                        onPressed: () {
                          _viewDate(provider, DateTime(viewingDate.year, viewingDate.month, viewingDate.day - 1));
                        },
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: viewingDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now(),
                          );
                          
                          if (picked != null && mounted) {
                            _viewDate(provider, picked);
                          }
                        },
                        icon: Icon(Icons.calendar_month, size: 20, color: cs.onSurface),
                        label: Text(
                          dateLabel,
                          style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w600, color: cs.onSurface),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.chevron_right),
                            onPressed: isToday
                                ? null
                                : () {
                                    _viewDate(provider, DateTime(viewingDate.year, viewingDate.month, viewingDate.day + 1));
                                  },
                          ),
                          IconButton(
                            key: const Key('closingReport'),
                            tooltip: 'Closing report',
                            icon: const Icon(Icons.summarize_outlined),
                            onPressed: () => ClosingReportDialog.show(context, viewingDate, restaurantName),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _SummaryCard(
                          title: 'Orders',
                          value: '${summary['count']}',
                          icon: Icons.receipt_long,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _SummaryCard(
                          title: 'Revenue',
                          value: '$currencySymbol${(summary['revenue'] as double).toStringAsFixed(2)}',
                          icon: Icons.payments_outlined,
                          color: Colors.green.shade500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Search Bar
                  TextField(
                    controller: _searchController,
                    onChanged: (value) => provider.search(value),
                    decoration: InputDecoration(
                      hintText: 'Search by Receipt #, Customer, or Order #',
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: cs.surfaceContainerHighest,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                  ),
                ],
              ),
            ),
            
            if (!provider.isSearching &&
                (summary['count'] as int) > provider.receipts.length)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(
                  '${(summary['count'] as int) - provider.receipts.length} of this '
                  'day\'s orders can\'t be displayed. The totals above include them.',
                  key: const Key('unreadableOrders'),
                  style: TextStyle(color: cs.error),
                ),
              ),

            // Receipt List
                    Expanded(
                      child: receipts.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.search_off,
                                      size: 64, color: cs.onSurfaceVariant.withValues(alpha: 0.3)),
                                  const SizedBox(height: 12),
                                  Text(provider.isSearching ? 'No results found' : 'No orders for this date',
                                      style: GoogleFonts.inter(fontSize: 16, color: cs.onSurfaceVariant)),
                                ],
                              ),
                            )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: receipts.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final receipt = receipts[index];
                        return Card(
                          elevation: 1,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            leading: CircleAvatar(
                              backgroundColor: cs.primaryContainer,
                              child: Icon(Icons.receipt, color: cs.primary),
                            ),
                            title: Text('Receipt #${receipt.id}',
                                style: GoogleFonts.outfit(fontWeight: FontWeight.w600)),
                            subtitle: Text(
                                [
                                  DateFormat('h:mm a').format(receipt.dateTime),
                                  receipt.orderType,
                                  ?tableLabel(receipt.orderType, receipt.tableNumber),
                                ].join(' • '),
                                style: GoogleFonts.inter(fontSize: 12, color: cs.onSurfaceVariant)),
                            trailing: Text(
                              '$currencySymbol${receipt.grandTotal.toStringAsFixed(2)}',
                              style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w700, fontSize: 16, color: cs.primary),
                            ),
                            onTap: () {
                              Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => ReceiptScreen(
                                          receipt: receipt,
                                          restaurantName: restaurantName)));
                            },
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text(value,
                  style: GoogleFonts.outfit(
                      fontSize: 22, fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }
}
