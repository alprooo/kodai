import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../store/presentation/store_scope.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../../billing/presentation/pages/home_page.dart';
import '../../../product/presentation/bloc/product_bloc.dart';
import '../../../product/presentation/pages/product_list_page.dart';
import '../../../transactions/presentation/bloc/transaction_bloc.dart';
import '../../../transactions/presentation/pages/transactions_page.dart';

class PosShell extends StatefulWidget {
  final AppUser user;
  const PosShell({super.key, required this.user});

  @override
  State<PosShell> createState() => _PosShellState();
}

class _PosShellState extends State<PosShell> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    context.read<ProductBloc>().add(LoadProducts());
    context
        .read<TransactionBloc>()
        .add(LoadTransactions(ActiveStore.of(context).today()));
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      TickerMode(
        enabled: _selectedIndex == 0,
        child: HomePage(isActive: _selectedIndex == 0),
      ),
      ProductListPage(embedded: true, isActive: _selectedIndex == 1),
      const TransactionsPage(),
    ];
    return Scaffold(
      // The scanner and cart are nested inside this shell. Let dialogs and
      // sheets manage the keyboard so the shell does not squeeze the active
      // page into an overflow while editing a cart quantity.
      resizeToAvoidBottomInset: false,
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppTheme.borderColor)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (index) {
            if (index == _selectedIndex) return;
            ScaffoldMessenger.of(context).removeCurrentSnackBar();
            setState(() => _selectedIndex = index);
          },
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.qr_code_scanner),
                selectedIcon:
                    Icon(Icons.qr_code_scanner, color: AppTheme.primaryColor),
                label: 'Pindai'),
            NavigationDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon:
                    Icon(Icons.inventory_2, color: AppTheme.primaryColor),
                label: 'Stok'),
            NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon:
                    Icon(Icons.receipt_long, color: AppTheme.primaryColor),
                label: 'Transaksi'),
          ],
        ),
      ),
    );
  }
}
