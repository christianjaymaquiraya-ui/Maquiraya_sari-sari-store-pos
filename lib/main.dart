import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'data/app_database.dart';
import 'firebase_options.dart';
import 'providers/app_providers.dart';
import 'screens/inventory_screen.dart';
import 'screens/login_screen.dart';
import 'screens/pos_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/transactions_screen.dart';
import 'screens/utang_screen.dart';
import 'theme/app_theme.dart';

// ── App-wide constants ─────────────────────────────────────────────────────────

const _primaryGreen = Color(0xFF007953);
const _scaffoldBg = Color(0xFFE2E8F0);

final _peso = NumberFormat.currency(locale: 'en_PH', symbol: '₱');

// ── Entry point ────────────────────────────────────────────────────────────────

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await AppDatabase.initPlatform();
  runApp(const ProviderScope(child: SariSariApp()));
}

// ── Root App ───────────────────────────────────────────────────────────────────

class SariSariApp extends StatelessWidget {
  const SariSariApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Jimmy's Variety Store",
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasData) return const HomeShell();
          return const LoginScreen();
        },
      ),
    );
  }
}

// ── Home Shell (Main Layout) ───────────────────────────────────────────────────

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  // ── RBAC state (NO manual TabController, NO ticker mixin) ───────────
  String _userRole = '';
  String _displayName = '';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchUserRole();
  }

  Future<void> _fetchUserRole() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        _applyDefaults();
        return;
      }

      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get()
          .timeout(const Duration(seconds: 3));

      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        if (mounted) {
          setState(() {
            _userRole = (data['role'] as String?)?.toLowerCase() ?? 'cashier';
            _displayName = (data['name'] as String?) ??
                (data['displayName'] as String?) ??
                FirebaseAuth.instance.currentUser?.email?.split('@').first ??
                'User';
            _isLoading = false;
          });
        }
      } else {
        _applyDefaults();
      }
    } catch (e) {
      debugPrint('Error fetching user role: $e');
      _applyDefaults();
    }
  }

  void _applyDefaults() {
    if (!mounted) return;
    setState(() {
      _userRole = 'cashier';
      _displayName =
          FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'User';
      _isLoading = false;
    });
  }

  // ── Tab definitions per role ────────────────────────────────────────
  List<_TabDef> get _tabs => _userRole == 'cashier'
      ? const [
          _TabDef(Icons.storefront_outlined, 'POS'),
          _TabDef(Icons.receipt_long_outlined, 'Transactions'),
          _TabDef(Icons.account_balance_wallet_outlined, 'Utang'),
        ]
      : const [
          _TabDef(Icons.storefront_outlined, 'POS'),
          _TabDef(Icons.inventory_2_outlined, 'Inventory'),
          _TabDef(Icons.receipt_long_outlined, 'Transactions'),
          _TabDef(Icons.account_balance_wallet_outlined, 'Utang'),
          _TabDef(Icons.bar_chart_outlined, 'Reports'),
        ];

  List<Widget> get _tabScreens => _userRole == 'cashier'
      ? const [POSScreen(), TransactionsScreen(), UtangScreen()]
      : const [
          POSScreen(),
          InventoryScreen(),
          TransactionsScreen(),
          UtangScreen(),
          ReportsScreen(),
        ];

  // ── Logout handler ───────────────────────────────────────────────────
  Future<void> _handleLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await FirebaseAuth.instance.signOut();
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
        );
      }
    }
  }

  // ── Build ────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    // ── Loading state ─────────────────────────────────────────────────
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: _scaffoldBg,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: _primaryGreen),
              SizedBox(height: 16),
              Text(
                'Loading your workspace…',
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // ── Live stats from providers ──────────────────────────────────────
    final dashAsync = ref.watch(dashboardProvider);
    final productsAsync = ref.watch(productListProvider);

    final todaySales = dashAsync.whenOrNull(
      data: (s) => _peso.format(s.totalSales),
    ) ??
        '₱0.00';
    final txCount = dashAsync.whenOrNull(
      data: (s) => '${s.transactionCount}',
    ) ??
        '0';
    final productCount = productsAsync.whenOrNull(
      data: (list) => '${list.length}',
    ) ??
        '0';
    final lowStockCount = productsAsync.whenOrNull(
          data: (list) => list.where((p) =>
              p.trackStock && p.stock > 0 && p.stock <= p.lowStockAlert).length,
        ) ??
        0;
    final outOfStockCount = productsAsync.whenOrNull(
          data: (list) => list.where((p) =>
              p.trackStock && p.stock <= 0).length,
        ) ??
        0;

    // ── DefaultTabController wraps Scaffold — no manual ticker needed ──
    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        backgroundColor: _scaffoldBg,
        appBar: _buildAppBar(
          todaySales: todaySales,
          txCount: txCount,
          productCount: productCount,
          lowStockCount: lowStockCount,
          outOfStockCount: outOfStockCount,
        ),
        body: TabBarView(
          physics: const NeverScrollableScrollPhysics(),
          children: _tabScreens,
        ),
      ),
    );
  }

  // ── AppBar builder ───────────────────────────────────────────────────
  PreferredSizeWidget _buildAppBar({
    required String todaySales,
    required String txCount,
    required String productCount,
    required int lowStockCount,
    required int outOfStockCount,
  }) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isNarrow = screenWidth < 600;
    final roleLabelCapitalized = _userRole.isEmpty
        ? 'User'
        : '${_userRole[0].toUpperCase()}${_userRole.substring(1)}';

    return AppBar(
      backgroundColor: _primaryGreen,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: isNarrow ? 56 : 68,
      automaticallyImplyLeading: false,
      titleSpacing: isNarrow ? 12 : 20,

      // ── Left side: Logo + Title ─────────────────────────────────────
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: EdgeInsets.all(isNarrow ? 6 : 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.storefront, color: Colors.white, size: isNarrow ? 20 : 24),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isNarrow ? 'JM Variety' : 'JM Variety Store',
                style: TextStyle(
                  fontSize: isNarrow ? 15 : 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: 0.3,
                ),
              ),
              if (!isNarrow) ...[
                const SizedBox(height: 2),
                Text(
                  'Point of Sale System',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.7),
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),

      // ── Right side: Stats, Profile, Logout ──────────────────────────
      actions: [
        // ── Stock Alert Badges (compact on narrow) ─────────────────
        if (!isNarrow) ...[
          if (lowStockCount > 0)
            InkWell(
              onTap: () {
                if (_userRole != 'cashier') {
                  ref.read(stockFilterProvider.notifier).state = StockFilter.lowStock;
                  DefaultTabController.of(context).animateTo(1);
                }
              },
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFFA4C639),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        size: 16, color: Color(0xFFA4C639)),
                    const SizedBox(width: 6),
                    Text(
                      '$lowStockCount low stock',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFA4C639),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (lowStockCount > 0 && outOfStockCount > 0)
            const SizedBox(width: 8),
          if (outOfStockCount > 0)
            InkWell(
              onTap: () {
                if (_userRole != 'cashier') {
                  ref.read(stockFilterProvider.notifier).state = StockFilter.outOfStock;
                  DefaultTabController.of(context).animateTo(1);
                }
              },
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.redAccent,
                    width: 1.5,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 16, color: Colors.redAccent),
                    const SizedBox(width: 6),
                    Text(
                      '$outOfStockCount out of stock',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.redAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(width: 20),

          // ── Stat columns (hidden on narrow) ─────────────────────────
          _AppBarStat(label: "Today's Sales", value: todaySales),
          const SizedBox(width: 12),
          const SizedBox(
            height: 32,
            child: VerticalDivider(
              color: Colors.white38,
              thickness: 1,
              indent: 6,
              endIndent: 6,
            ),
          ),
          const SizedBox(width: 12),
          _AppBarStat(label: 'Transactions', value: txCount),
          const SizedBox(width: 12),
          const SizedBox(
            height: 32,
            child: VerticalDivider(
              color: Colors.white38,
              thickness: 1,
              indent: 6,
              endIndent: 6,
            ),
          ),
          const SizedBox(width: 12),
          _AppBarStat(label: 'Products', value: productCount),
          const SizedBox(width: 20),
        ],

        // ── User profile badge ────────────────────────────────────────
        if (isNarrow)
          // Compact: just an avatar circle
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFF005C40),
              borderRadius: BorderRadius.circular(17),
            ),
            alignment: Alignment.center,
            child: Text(
              _displayName.isNotEmpty
                  ? _displayName[0].toUpperCase()
                  : 'U',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF005C40),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.person_outline,
                    color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _userRole,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.65),
                        fontWeight: FontWeight.w400,
                        height: 1.2,
                      ),
                    ),
                    Text(
                      _displayName.isNotEmpty
                          ? _displayName
                          : roleLabelCapitalized,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        SizedBox(width: isNarrow ? 8 : 12),

        // ── Logout button ─────────────────────────────────────────────
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _handleLogout,
            borderRadius: BorderRadius.circular(8),
            splashColor: Colors.white24,
            highlightColor: Colors.white10,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: isNarrow ? 8 : 14,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: isNarrow
                  ? const Icon(Icons.logout, color: Colors.white, size: 18)
                  : const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.logout, color: Colors.white, size: 16),
                        SizedBox(width: 6),
                        Text(
                          'Logout',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
        SizedBox(width: isNarrow ? 8 : 20),
      ],

      // ── Tab Bar: dynamic based on role ──────────────────────────────
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(isNarrow ? 46 : 52),
        child: Container(
          color: Colors.white,
          child: TabBar(
            isScrollable: !isNarrow,
            tabAlignment: isNarrow ? TabAlignment.fill : TabAlignment.start,
            indicatorColor: const Color(0xFF007953),
            indicatorWeight: 3,
            labelColor: const Color(0xFF007953),
            unselectedLabelColor: Colors.grey.shade600,
            dividerColor: Colors.grey.shade200,
            dividerHeight: 1,
            labelStyle: TextStyle(
              fontSize: isNarrow ? 12 : 14,
              fontWeight: FontWeight.w600,
            ),
            unselectedLabelStyle: TextStyle(
              fontSize: isNarrow ? 12 : 14,
              fontWeight: FontWeight.w500,
            ),
            tabs: _tabs
                .map((t) => Tab(
                      child: isNarrow
                          ? Icon(t.icon, size: 22)
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(t.icon, size: 20),
                                const SizedBox(width: 8),
                                Text(t.label),
                              ],
                            ),
                    ))
                .toList(),
          ),
        ),
      ),
    );
  }
}

// ── Tab definition helper ──────────────────────────────────────────────────────

class _TabDef {
  const _TabDef(this.icon, this.label);
  final IconData icon;
  final String label;
}

// ── AppBar stat column widget ──────────────────────────────────────────────────

class _AppBarStat extends StatelessWidget {
  const _AppBarStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: Colors.white.withValues(alpha: 0.6),
            fontWeight: FontWeight.w500,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

