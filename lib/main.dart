import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:share_plus/share_plus.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR', null);
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState()..init(),
      child: const MyApp(),
    ),
  );
}

String newId() => DateTime.now().millisecondsSinceEpoch.toString();

// ================= MODELES =================

class CategoryModel {
  String id;
  String name;
  int iconCode;
  int colorValue;
  double budget;
  CategoryModel({required this.id, required this.name, required this.iconCode, required this.colorValue, this.budget = 0});
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'iconCode': iconCode, 'colorValue': colorValue, 'budget': budget};
  factory CategoryModel.fromJson(Map<String, dynamic> j) => CategoryModel(id: j['id'], name: j['name'], iconCode: j['iconCode'], colorValue: j['colorValue'], budget: (j['budget'] as num).toDouble());
  IconData get icon => IconData(iconCode, fontFamily: 'MaterialIcons');
  Color get color => Color(colorValue);
}

// MODIF 3 : Plus de isIncome, une operation = un achat / depense
class ExpenseModel {
  String id;
  String title;
  double amount;
  String categoryId;
  DateTime date;
  String note;
  ExpenseModel({required this.id, required this.title, required this.amount, required this.categoryId, required this.date, this.note = ''});
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'amount': amount, 'categoryId': categoryId, 'date': date.toIso8601String(), 'note': note};
  factory ExpenseModel.fromJson(Map<String, dynamic> j) => ExpenseModel(id: j['id'], title: j['title'], amount: (j['amount'] as num).toDouble(), categoryId: j['categoryId'], date: DateTime.parse(j['date']), note: j['note'] ?? '');
}

// ================= STATE =================

class AppState extends ChangeNotifier {
  List<CategoryModel> categories = [];
  List<ExpenseModel> expenses = [];
  DateTime selectedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  double monthlyBudget = 5000;
  bool budgetEqualsCategories = false;
  String currency = 'MAD';
  String language = 'fr';
  ThemeMode themeMode = ThemeMode.light;
  String userName = '';
  bool isLogged = false;
  String searchQuery = '';
  String sortMode = 'date';
  double savingsGoal = 1000;
  // MODIF 1 : Masquer / Afficher budgets par categorie
  bool showCategoryBudgets = true;

  List<ExpenseModel> get monthExpenses {
    List<ExpenseModel> list = expenses.where((e) => e.date.year == selectedMonth.year && e.date.month == selectedMonth.month).toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  List<ExpenseModel> get filteredExpenses {
    List<ExpenseModel> list = monthExpenses;
    if (searchQuery.isNotEmpty) {
      list = list.where((e) => e.title.toLowerCase().contains(searchQuery.toLowerCase())).toList();
    }
    if (sortMode == 'montant') {
      list.sort((a, b) => b.amount.compareTo(a.amount));
    } else if (sortMode == 'titre') {
      list.sort((a, b) => a.title.compareTo(b.title));
    }
    return list;
  }

  double get totalExpense {
    double s = 0;
    for (var e in monthExpenses) { s += e.amount; }
    return s;
  }

  // MODIF 3 : Reste = Budget - Depenses (plus de revenus)
  double get balance => effectiveBudget - totalExpense;
  double get remaining => effectiveBudget - totalExpense;

  double get sumCategoryBudgets {
    double s = 0;
    for (var c in categories) { s += c.budget; }
    return s;
  }

  double get effectiveBudget {
    if (budgetEqualsCategories) return sumCategoryBudgets;
    return monthlyBudget;
  }

  double spentForCategory(String id) {
    double s = 0;
    for (var e in monthExpenses) { if (e.categoryId == id) s += e.amount; }
    return s;
  }

  String fmt(double v) => NumberFormat('#,##0.00', 'fr_FR').format(v);

  CategoryModel categoryById(String id) {
    for (var c in categories) { if (c.id == id) return c; }
    return categories.first;
  }

  Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    monthlyBudget = p.getDouble('monthlyBudget') ?? 5000;
    budgetEqualsCategories = p.getBool('budgetEquals') ?? false;
    currency = p.getString('currency') ?? 'MAD';
    language = p.getString('language') ?? 'fr';
    themeMode = ThemeMode.values[p.getInt('theme') ?? 0];
    userName = p.getString('userName') ?? '';
    isLogged = p.getBool('isLogged') ?? false;
    savingsGoal = p.getDouble('savingsGoal') ?? 1000;
    showCategoryBudgets = p.getBool('showCategoryBudgets') ?? true;
    final c = p.getString('categories');
    if (c != null) {
      categories = (jsonDecode(c) as List).map((e) => CategoryModel.fromJson(e)).toList();
    } else {
      categories = [
        CategoryModel(id: '1', name: 'Alimentation', iconCode: Icons.restaurant.codePoint, colorValue: Colors.orange.value, budget: 1500),
        CategoryModel(id: '2', name: 'Transport', iconCode: Icons.directions_car.codePoint, colorValue: Colors.blue.value, budget: 800),
        CategoryModel(id: '3', name: 'Logement', iconCode: Icons.home.codePoint, colorValue: Colors.brown.value, budget: 1200),
        CategoryModel(id: '4', name: 'Sante', iconCode: Icons.local_hospital.codePoint, colorValue: Colors.red.value, budget: 500),
        CategoryModel(id: '5', name: 'Loisirs', iconCode: Icons.movie.codePoint, colorValue: Colors.purple.value, budget: 400),
        CategoryModel(id: '6', name: 'Shopping', iconCode: Icons.shopping_bag.codePoint, colorValue: Colors.pink.value, budget: 600),
      ];
    }
    final ex = p.getString('expenses');
    if (ex != null) expenses = (jsonDecode(ex) as List).map((e) => ExpenseModel.fromJson(e)).toList();
    notifyListeners();
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setDouble('monthlyBudget', monthlyBudget);
    await p.setBool('budgetEquals', budgetEqualsCategories);
    await p.setString('currency', currency);
    await p.setString('language', language);
    await p.setInt('theme', themeMode.index);
    await p.setString('userName', userName);
    await p.setBool('isLogged', isLogged);
    await p.setDouble('savingsGoal', savingsGoal);
    await p.setBool('showCategoryBudgets', showCategoryBudgets);
    await p.setString('categories', jsonEncode(categories.map((e) => e.toJson()).toList()));
    await p.setString('expenses', jsonEncode(expenses.map((e) => e.toJson()).toList()));
  }

  void prevMonth() { selectedMonth = DateTime(selectedMonth.year, selectedMonth.month - 1, 1); notifyListeners(); }
  void nextMonth() { selectedMonth = DateTime(selectedMonth.year, selectedMonth.month + 1, 1); notifyListeners(); }
  void goToday() { selectedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1); notifyListeners(); }
  void setSearch(String v) { searchQuery = v; notifyListeners(); }
  void setSort(String v) { sortMode = v; notifyListeners(); }
  void setTheme(ThemeMode m) { themeMode = m; notifyListeners(); save(); }
  void setLanguage(String l) { language = l; notifyListeners(); save(); }
  void setCurrency(String c) { currency = c; notifyListeners(); save(); }
  void setMonthlyBudget(double v) { monthlyBudget = v; notifyListeners(); save(); }
  void setBudgetEquals(bool v) { budgetEqualsCategories = v; notifyListeners(); save(); }
  void setSavingsGoal(double v) { savingsGoal = v; notifyListeners(); save(); }
  void toggleCategoryBudgets() { showCategoryBudgets = !showCategoryBudgets; notifyListeners(); save(); }
  void login(String name) { userName = name; isLogged = true; notifyListeners(); save(); }

  void addCategory(CategoryModel c) { categories.add(c); notifyListeners(); save(); }
  void updateCategory(CategoryModel c) { int i = categories.indexWhere((x) => x.id == c.id); if (i != -1) categories[i] = c; notifyListeners(); save(); }
  void deleteCategory(String id) { categories.removeWhere((c) => c.id == id); expenses.removeWhere((e) => e.categoryId == id); notifyListeners(); save(); }
  void addExpense(ExpenseModel e) { expenses.insert(0, e); notifyListeners(); save(); }
  void updateExpense(ExpenseModel e) { int i = expenses.indexWhere((x) => x.id == e.id); if (i != -1) expenses[i] = e; notifyListeners(); save(); }
  void deleteExpense(String id) { expenses.removeWhere((e) => e.id == id); notifyListeners(); save(); }
  void duplicateExpense(ExpenseModel e) { expenses.insert(0, ExpenseModel(id: newId(), title: '${e.title} (copie)', amount: e.amount, categoryId: e.categoryId, date: e.date, note: e.note)); notifyListeners(); save(); }
  void moveExpense(String id, DateTime newDate) { int i = expenses.indexWhere((x) => x.id == id); if (i != -1) { expenses[i].date = newDate; notifyListeners(); save(); } }

  String exportCsv() {
    String csv = 'Date;Titre;Categorie;Montant;Devise\n';
    for (var e in monthExpenses) {
      csv += '${DateFormat('dd/MM/yyyy').format(e.date)};${e.title};${categoryById(e.categoryId).name};${e.amount};$currency\n';
    }
    return csv;
  }
}

// ================= APP - MODIF 2 : PLEIN ECRAN =================

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return MaterialApp(
      title: 'Gestion Depenses',
      debugShowCheckedModeBanner: false,
      themeMode: s.themeMode,
      theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal)),
      darkTheme: ThemeData.dark(useMaterial3: true).copyWith(colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal, brightness: Brightness.dark)),
      home: const MainShell(),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int idx = 0;
  @override
  Widget build(BuildContext context) {
    List<Widget> pages = const [HomePage(), StatsPage(), HistoryPage(), SettingsPage()];
    return Scaffold(
      extendBody: true,
      body: SizedBox(width: double.infinity, height: double.infinity, child: pages[idx]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: idx,
        onDestinationSelected: (i) => setState(() => idx = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.grid_view), label: 'Accueil'),
          NavigationDestination(icon: Icon(Icons.pie_chart), label: 'Statistiques'),
          NavigationDestination(icon: Icon(Icons.list), label: 'Historique'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Reglages'),
        ],
      ),
      floatingActionButton: (idx == 0 || idx == 2)
          ? FloatingActionButton.extended(onPressed: () => openExpenseForm(context, null), icon: const Icon(Icons.add), label: const Text('Ajouter'))
          : null,
    );
  }
}

// ================= COMMUN =================

class MonthSelector extends StatelessWidget {
  const MonthSelector({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String label = DateFormat('MMMM yyyy', 'fr_FR').format(s.selectedMonth);
    String cap = label[0].toUpperCase() + label.substring(1);
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(onPressed: s.prevMonth, icon: const Icon(Icons.chevron_left)),
            TextButton(onPressed: s.goToday, child: Text(cap, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
            IconButton(onPressed: s.nextMonth, icon: const Icon(Icons.chevron_right)),
          ],
        ),
      ),
    );
  }
}

class ExpenseTile extends StatelessWidget {
  final ExpenseModel e;
  const ExpenseTile({super.key, required this.e});
  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final cat = s.categoryById(e.categoryId);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(backgroundColor: cat.color.withAlpha(40), child: Icon(cat.icon, color: cat.color)),
        title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('${cat.name} - ${DateFormat('dd MMM yyyy').format(e.date)}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('-${s.fmt(e.amount)} ${s.currency}', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'edit') openExpenseForm(context, e);
                if (v == 'copy') s.duplicateExpense(e);
                if (v == 'delete') s.deleteExpense(e.id);
                if (v == 'move') {
                  DateTime? d = await showDatePicker(context: context, initialDate: e.date, firstDate: DateTime(2020), lastDate: DateTime(2035));
                  if (d != null) s.moveExpense(e.id, d);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Modifier')),
                PopupMenuItem(value: 'copy', child: Text('Copier')),
                PopupMenuItem(value: 'move', child: Text('Deplacer')),
                PopupMenuItem(value: 'delete', child: Text('Supprimer', style: TextStyle(color: Colors.red))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

void openExpenseForm(BuildContext context, ExpenseModel? existing) {
  showModalBottomSheet(context: context, isScrollControlled: true, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))), builder: (_) => ExpenseFormSheet(existing: existing));
}

void openCategoryForm(BuildContext context, CategoryModel? existing) {
  showModalBottomSheet(context: context, isScrollControlled: true, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))), builder: (_) => CategoryFormSheet(existing: existing));
}

void openCategoryManager(BuildContext context) {
  showModalBottomSheet(context: context, isScrollControlled: true, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))), builder: (_) => const CategoryManagerSheet());
}

// ================= ACCUEIL =================

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool showSearch = false;
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    double progress = 0;
    if (s.effectiveBudget > 0) progress = (s.totalExpense / s.effectiveBudget).clamp(0.0, 1.0);
    double savingsProgress = 0;
    if (s.savingsGoal > 0) savingsProgress = (s.remaining / s.savingsGoal).clamp(0.0, 1.0);
    return Scaffold(
      appBar: AppBar(
        title: showSearch ? TextField(autofocus: true, decoration: const InputDecoration(hintText: 'Rechercher...', border: InputBorder.none), onChanged: s.setSearch) : const Text('Tableau de bord'),
        centerTitle: true,
        actions: [
          IconButton(icon: Icon(showSearch ? Icons.close : Icons.search), onPressed: () { setState(() => showSearch = !showSearch); if (!showSearch) s.setSearch(''); }),
          IconButton(icon: const Icon(Icons.share), onPressed: () { Share.share('Mes depenses ${DateFormat('MMMM yyyy').format(s.selectedMonth)}: Budget ${s.fmt(s.effectiveBudget)} ${s.currency}, Depenses ${s.fmt(s.totalExpense)} ${s.currency}, Reste ${s.fmt(s.remaining)} ${s.currency}'); }),
        ],
      ),
      body: SizedBox(
        width: double.infinity,
        height: double.infinity,
        child: Column(
          children: [
            const MonthSelector(),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF009688), Color(0xFF26C6B0)])),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Reste a depenser', style: TextStyle(color: Colors.white70)),
                          Text('${s.fmt(s.remaining)} ${s.currency}', style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Budget\n${s.fmt(s.effectiveBudget)} ${s.currency}', style: const TextStyle(color: Colors.white)),
                              Text('Depenses\n${s.fmt(s.totalExpense)} ${s.currency}', textAlign: TextAlign.right, style: const TextStyle(color: Colors.white)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Budget du mois', style: TextStyle(fontWeight: FontWeight.bold)), Text('${s.fmt(s.totalExpense)} / ${s.fmt(s.effectiveBudget)} ${s.currency}')]),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(value: progress, minHeight: 8, color: progress > 0.9 ? Colors.red : Colors.teal, backgroundColor: Colors.grey[300]),
                          const SizedBox(height: 6),
                          Text('${(progress * 100).toStringAsFixed(0)}% utilise'),
                          const SizedBox(height: 10),
                          SwitchListTile(title: const Text('Budget = somme des budgets par categorie', style: TextStyle(fontSize: 14)), subtitle: Text('Somme actuelle: ${s.fmt(s.sumCategoryBudgets)} ${s.currency}'), value: s.budgetEqualsCategories, onChanged: s.setBudgetEquals),
                          if (!s.budgetEqualsCategories)
                            ListTile(leading: const Icon(Icons.edit), title: const Text('Modifier budget mensuel'), trailing: Text('${s.fmt(s.monthlyBudget)} ${s.currency}'), onTap: () => showBudgetDialog(context)),
                          const Divider(),
                          ListTile(leading: const Icon(Icons.savings, color: Colors.teal), title: const Text('Objectif epargne'), subtitle: LinearProgressIndicator(value: savingsProgress, color: Colors.teal), trailing: Text('${s.fmt(s.remaining)} / ${s.fmt(s.savingsGoal)}')),
                        ],
                      ),
                    ),
                    // MODIF 1 : Titre + bouton Masquer / Afficher
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Budgets par categorie', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                          Row(
                            children: [
                              IconButton(icon: Icon(s.showCategoryBudgets ? Icons.visibility_off : Icons.visibility, size: 20), tooltip: s.showCategoryBudgets ? 'Masquer' : 'Afficher', onPressed: s.toggleCategoryBudgets),
                              TextButton.icon(onPressed: () => openCategoryManager(context), icon: const Icon(Icons.settings, size: 18), label: const Text('Gerer')),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // MODIF 1 : Si masque, on ne montre rien, les operations montent
                    if (s.showCategoryBudgets)
                      for (var c in s.categories) CategoryBudgetTile(cat: c),
                    if (!s.showCategoryBudgets)
                      const Padding(padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: Text('Budgets masques - plus de place pour vos achats', style: TextStyle(color: Colors.grey, fontSize: 12))),
                    const SizedBox(height: 12),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Dernieres operations d\'achat', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                    const SizedBox(height: 8),
                    if (s.filteredExpenses.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Aucune operation. Ajoutez un achat !'))),
                    // MODIF 1 : Quand masque, on affiche 20 operations au lieu de 10
                    for (var e in s.filteredExpenses.take(s.showCategoryBudgets ? 10 : 20)) ExpenseTile(e: e),
                    const SizedBox(height: 90),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CategoryBudgetTile extends StatelessWidget {
  final CategoryModel cat;
  const CategoryBudgetTile({super.key, required this.cat});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    double spent = s.spentForCategory(cat.id);
    double p = 0;
    if (cat.budget > 0) p = (spent / cat.budget).clamp(0.0, 1.0);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(backgroundColor: cat.color.withAlpha(40), child: Icon(cat.icon, color: cat.color)),
        title: Text(cat.name),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [LinearProgressIndicator(value: p, color: p > 0.9 ? Colors.red : cat.color, backgroundColor: Colors.grey[200], minHeight: 6), Text('${s.fmt(spent)} / ${s.fmt(cat.budget)} ${s.currency}')]),
        trailing: IconButton(icon: const Icon(Icons.edit, size: 20), onPressed: () => openCategoryForm(context, cat)),
      ),
    );
  }
}

void showBudgetDialog(BuildContext context) {
  final s = context.read<AppState>();
  final ctrl = TextEditingController(text: s.monthlyBudget.toStringAsFixed(0));
  showDialog(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('Budget mensuel'),
      content: TextField(controller: ctrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Montant')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        ElevatedButton(onPressed: () { double v = double.tryParse(ctrl.text) ?? 0; s.setMonthlyBudget(v); Navigator.pop(context); }, child: const Text('Enregistrer')),
      ],
    ),
  );
}

// ================= STATS =================

class StatsPage extends StatelessWidget {
  const StatsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Statistiques'), centerTitle: true, actions: [IconButton(icon: const Icon(Icons.share), onPressed: () => Share.share('Statistiques ${DateFormat('MMMM yyyy').format(s.selectedMonth)}: Depenses ${s.fmt(s.totalExpense)} ${s.currency}, Reste ${s.fmt(s.remaining)} ${s.currency}'))]),
      body: SizedBox(
        width: double.infinity,
        height: double.infinity,
        child: Column(
          children: [
            const MonthSelector(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [Column(children: [const Text('Budget'), Text('${s.fmt(s.effectiveBudget)} ${s.currency}', style: const TextStyle(color: Colors.teal, fontWeight: FontWeight.bold))]), Column(children: [const Text('Depenses'), Text('${s.fmt(s.totalExpense)} ${s.currency}', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold))]), Column(children: [const Text('Reste'), Text('${s.fmt(s.remaining)} ${s.currency}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold))])]))),
                  const SizedBox(height: 12),
                  const Text('Par categorie', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                  for (var c in s.categories) StatsCategoryTile(cat: c),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(onPressed: () => Share.share(s.exportCsv()), icon: const Icon(Icons.download), label: const Text('Exporter CSV')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StatsCategoryTile extends StatelessWidget {
  final CategoryModel cat;
  const StatsCategoryTile({super.key, required this.cat});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    double spent = s.spentForCategory(cat.id);
    if (spent == 0) return const SizedBox.shrink();
    double pct = 0;
    if (s.totalExpense > 0) pct = spent / s.totalExpense;
    return Card(child: ListTile(leading: Icon(cat.icon, color: cat.color), title: Text(cat.name), subtitle: LinearProgressIndicator(value: pct, color: cat.color), trailing: Text('${s.fmt(spent)} ${s.currency} - ${(pct * 100).toStringAsFixed(0)}%')));
  }
}

// ================= HISTORIQUE =================

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Historique'), centerTitle: true, actions: [IconButton(icon: const Icon(Icons.share), onPressed: () => Share.share('Historique de mes depenses'))]),
      body: SizedBox(
        width: double.infinity,
        height: double.infinity,
        child: Column(
          children: [
            const MonthSelector(),
            Padding(padding: const EdgeInsets.all(12), child: TextField(decoration: InputDecoration(hintText: 'Rechercher un achat...', prefixIcon: const Icon(Icons.search), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), onChanged: s.setSearch)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [const Text('Trier : '), ChoiceChip(label: const Text('Date'), selected: s.sortMode == 'date', onSelected: (_) => s.setSort('date')), const SizedBox(width: 6), ChoiceChip(label: const Text('Montant'), selected: s.sortMode == 'montant', onSelected: (_) => s.setSort('montant')), const SizedBox(width: 6), ChoiceChip(label: const Text('Titre'), selected: s.sortMode == 'titre', onSelected: (_) => s.setSort('titre'))]),
            ),
            Expanded(child: s.filteredExpenses.isEmpty ? const Center(child: Text('Aucune operation ce mois')) : ListView.builder(itemCount: s.filteredExpenses.length, itemBuilder: (_, i) => ExpenseTile(e: s.filteredExpenses[i]))),
          ],
        ),
      ),
    );
  }
}

// ================= REGLAGES =================

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Reglages'), centerTitle: true),
      body: SizedBox(
        width: double.infinity,
        height: double.infinity,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(child: ListTile(leading: CircleAvatar(child: Icon(s.isLogged ? Icons.person : Icons.login)), title: Text(s.isLogged ? 'Connecte: ${s.userName}' : 'Se connecter'), subtitle: Text(s.isLogged ? 'Compte connecte' : 'Connectez-vous pour synchroniser'), trailing: const Icon(Icons.chevron_right), onTap: () => showLoginDialog(context))),
            const SizedBox(height: 8),
            const Text('Themes', style: TextStyle(fontWeight: FontWeight.bold)),
            Card(child: Column(children: [RadioListTile<ThemeMode>(title: const Text('Clair'), value: ThemeMode.light, groupValue: s.themeMode, onChanged: (v) { if (v != null) s.setTheme(v); }), RadioListTile<ThemeMode>(title: const Text('Sombre'), value: ThemeMode.dark, groupValue: s.themeMode, onChanged: (v) { if (v != null) s.setTheme(v); }), RadioListTile<ThemeMode>(title: const Text('Systeme'), value: ThemeMode.system, groupValue: s.themeMode, onChanged: (v) { if (v != null) s.setTheme(v); })])),
            const SizedBox(height: 8),
            const Text('Langages', style: TextStyle(fontWeight: FontWeight.bold)),
            Card(child: Column(children: [RadioListTile<String>(title: const Text('Francais'), value: 'fr', groupValue: s.language, onChanged: (v) { if (v != null) s.setLanguage(v); }), RadioListTile<String>(title: const Text('English'), value: 'en', groupValue: s.language, onChanged: (v) { if (v != null) s.setLanguage(v); }), RadioListTile<String>(title: const Text('Arabe'), value: 'ar', groupValue: s.language, onChanged: (v) { if (v != null) s.setLanguage(v); })])),
            const SizedBox(height: 8),
            const Text('Devises', style: TextStyle(fontWeight: FontWeight.bold)),
            Card(child: Column(children: [for (var c in ['MAD', 'EUR', 'USD', 'DZD', 'TND']) RadioListTile<String>(title: Text(c), value: c, groupValue: s.currency, onChanged: (v) { if (v != null) s.setCurrency(v); })])),
            const SizedBox(height: 8),
            const Text('Affichage Accueil', style: TextStyle(fontWeight: FontWeight.bold)),
            Card(child: SwitchListTile(title: const Text('Afficher budgets par categorie'), subtitle: const Text('Si desactive, plus de place pour les achats'), value: s.showCategoryBudgets, onChanged: (_) => s.toggleCategoryBudgets())),
            Card(child: ListTile(leading: const Icon(Icons.category), title: const Text('Gerer les categories'), trailing: const Icon(Icons.chevron_right), onTap: () => openCategoryManager(context))),
            Card(child: ListTile(leading: const Icon(Icons.account_balance_wallet), title: const Text('Budget mensuel'), subtitle: Text('${s.fmt(s.monthlyBudget)} ${s.currency}'), trailing: const Icon(Icons.chevron_right), onTap: () => showBudgetDialog(context))),
            Card(child: ListTile(leading: const Icon(Icons.savings), title: const Text('Objectif epargne'), subtitle: Text('${s.fmt(s.savingsGoal)} ${s.currency}'), trailing: const Icon(Icons.chevron_right), onTap: () => showSavingsDialog(context))),
            Card(child: ListTile(leading: const Icon(Icons.download), title: const Text('Exporter CSV'), subtitle: const Text('Partager vos depenses du mois'), trailing: const Icon(Icons.chevron_right), onTap: () => Share.share(s.exportCsv()))),
            Card(child: ListTile(leading: const Icon(Icons.contact_mail), title: const Text('Contacter nous'), subtitle: const Text('support@mesdepenses.com'), trailing: const Icon(Icons.chevron_right), onTap: () { showDialog(context: context, builder: (_) => AlertDialog(title: const Text('Contacter nous'), content: const Text('Email: support@mesdepenses.com\nTelephone: +212 6 00 00 00 00\n\nEcrivez-nous, on vous repond en 24h.'), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))])); })),
            const Center(child: Padding(padding: EdgeInsets.all(12), child: Text('Gestion Depenses v4.0'))),
          ],
        ),
      ),
    );
  }
}

void showLoginDialog(BuildContext context) {
  final s = context.read<AppState>();
  final nameCtrl = TextEditingController(text: s.userName);
  showDialog(context: context, builder: (_) => AlertDialog(title: const Text('Se connecter'), content: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nom / Email', border: OutlineInputBorder())), const SizedBox(height: 10), const TextField(obscureText: true, decoration: InputDecoration(labelText: 'Mot de passe', border: OutlineInputBorder()))]), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')), ElevatedButton(onPressed: () { s.login(nameCtrl.text); Navigator.pop(context); }, child: const Text('Connexion'))]));
}

void showSavingsDialog(BuildContext context) {
  final s = context.read<AppState>();
  final ctrl = TextEditingController(text: s.savingsGoal.toStringAsFixed(0));
  showDialog(context: context, builder: (_) => AlertDialog(title: const Text('Objectif epargne'), content: TextField(controller: ctrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Montant')), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')), ElevatedButton(onPressed: () { s.setSavingsGoal(double.tryParse(ctrl.text) ?? 0); Navigator.pop(context); }, child: const Text('Enregistrer'))]));
}

// ================= FORMULAIRE OPERATION - MODIF 3 : QUE DES ACHATS =================

class ExpenseFormSheet extends StatefulWidget {
  final ExpenseModel? existing;
  const ExpenseFormSheet({super.key, this.existing});
  @override
  State<ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends State<ExpenseFormSheet> {
  late TextEditingController titleCtrl;
  late TextEditingController amountCtrl;
  late TextEditingController noteCtrl;
  late String catId;
  late DateTime date;

  @override
  void initState() {
    super.initState();
    titleCtrl = TextEditingController(text: widget.existing?.title ?? '');
    amountCtrl = TextEditingController(text: widget.existing != null ? widget.existing!.amount.toString() : '');
    noteCtrl = TextEditingController(text: widget.existing?.note ?? '');
    catId = widget.existing?.categoryId ?? '';
    date = widget.existing?.date ?? DateTime.now();
  }

  @override
  void dispose() { titleCtrl.dispose(); amountCtrl.dispose(); noteCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    if (catId.isEmpty && s.categories.isNotEmpty) catId = s.categories.first.id;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 16, right: 16, top: 12),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
            const SizedBox(height: 12),
            Text(widget.existing == null ? 'Nouvel achat' : 'Modifier achat', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Titre (ex: Courses)', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: amountCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Montant', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(value: catId, decoration: const InputDecoration(labelText: 'Categorie', border: OutlineInputBorder()), items: s.categories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(), onChanged: (v) { if (v != null) setState(() => catId = v); }),
            const SizedBox(height: 10),
            TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'Note (optionnel)', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            ListTile(leading: const Icon(Icons.calendar_today), title: Text(DateFormat('dd MMM yyyy').format(date)), onTap: () async { DateTime? d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2035)); if (d != null) setState(() => date = d); }),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, height: 48, child: ElevatedButton(onPressed: () { if (titleCtrl.text.isEmpty || amountCtrl.text.isEmpty || catId.isEmpty) return; double amt = double.tryParse(amountCtrl.text.replaceAll(',', '.')) ?? 0; if (widget.existing != null) { s.updateExpense(ExpenseModel(id: widget.existing!.id, title: titleCtrl.text, amount: amt, categoryId: catId, date: date, note: noteCtrl.text)); } else { s.addExpense(ExpenseModel(id: newId(), title: titleCtrl.text, amount: amt, categoryId: catId, date: date, note: noteCtrl.text)); } Navigator.pop(context); }, child: Text(widget.existing == null ? 'Ajouter achat' : 'Enregistrer'))),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

// ================= FORMULAIRE CATEGORIE =================

class CategoryFormSheet extends StatefulWidget {
  final CategoryModel? existing;
  const CategoryFormSheet({super.key, this.existing});
  @override
  State<CategoryFormSheet> createState() => _CategoryFormSheetState();
}

class _CategoryFormSheetState extends State<CategoryFormSheet> {
  late TextEditingController nameCtrl;
  late TextEditingController budgetCtrl;
  late int selectedIcon;
  late int selectedColor;
  final List<IconData> icons = [Icons.restaurant, Icons.directions_car, Icons.home, Icons.local_hospital, Icons.movie, Icons.shopping_bag, Icons.work, Icons.school, Icons.pets, Icons.category];
  final List<Color> colors = [Colors.orange, Colors.blue, Colors.brown, Colors.red, Colors.purple, Colors.pink, Colors.teal, Colors.green, Colors.amber, Colors.grey];

  @override
  void initState() {
    super.initState();
    nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    budgetCtrl = TextEditingController(text: widget.existing != null ? widget.existing!.budget.toStringAsFixed(0) : '0');
    selectedIcon = widget.existing?.iconCode ?? Icons.category.codePoint;
    selectedColor = widget.existing?.colorValue ?? Colors.teal.value;
  }

  @override
  void dispose() { nameCtrl.dispose(); budgetCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 16, right: 16, top: 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.existing == null ? 'Nouvelle categorie' : 'Modifier categorie', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nom de la categorie', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: budgetCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Budget par categorie', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            const Align(alignment: Alignment.centerLeft, child: Text('Icone:')),
            Wrap(spacing: 8, children: [for (var ic in icons) ChoiceChip(label: Icon(ic, size: 20), selected: selectedIcon == ic.codePoint, onSelected: (_) => setState(() => selectedIcon = ic.codePoint))]),
            const SizedBox(height: 10),
            const Align(alignment: Alignment.centerLeft, child: Text('Couleur:')),
            Wrap(spacing: 8, children: [for (var c in colors) GestureDetector(onTap: () => setState(() => selectedColor = c.value), child: CircleAvatar(backgroundColor: c, radius: selectedColor == c.value ? 20 : 15, child: selectedColor == c.value ? const Icon(Icons.check, color: Colors.white, size: 16) : null))]),
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, height: 48, child: ElevatedButton(onPressed: () { if (nameCtrl.text.isEmpty) return; double b = double.tryParse(budgetCtrl.text) ?? 0; if (widget.existing != null) { s.updateCategory(CategoryModel(id: widget.existing!.id, name: nameCtrl.text, iconCode: selectedIcon, colorValue: selectedColor, budget: b)); } else { s.addCategory(CategoryModel(id: newId(), name: nameCtrl.text, iconCode: selectedIcon, colorValue: selectedColor, budget: b)); } Navigator.pop(context); }, child: Text(widget.existing == null ? 'Creer' : 'Enregistrer'))),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

// ================= GESTION CATEGORIES =================

class CategoryManagerSheet extends StatelessWidget {
  const CategoryManagerSheet({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: Column(
        children: [
          const Padding(padding: EdgeInsets.all(16), child: Text('Gerer les categories', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          Expanded(child: ListView.builder(itemCount: s.categories.length, itemBuilder: (_, i) { final c = s.categories[i]; return ListTile(leading: CircleAvatar(backgroundColor: c.color.withAlpha(40), child: Icon(c.icon, color: c.color)), title: Text(c.name), subtitle: Text('Budget: ${s.fmt(c.budget)} ${s.currency}'), trailing: Row(mainAxisSize: MainAxisSize.min, children: [IconButton(icon: const Icon(Icons.edit), onPressed: () => openCategoryForm(context, c)), IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => s.deleteCategory(c.id))])); })),
          Padding(padding: const EdgeInsets.all(16), child: SizedBox(width: double.infinity, child: ElevatedButton.icon(onPressed: () => openCategoryForm(context, null), icon: const Icon(Icons.add), label: const Text('Nouvelle categorie')))),
        ],
      ),
    );
  }
}