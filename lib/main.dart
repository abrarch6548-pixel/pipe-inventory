// ==========================================
// SAARI OIL FIELD SERVICES - PIPE INVENTORY
// COMPLETE APPLICATION (UPDATED v6.0)
// ==========================================

import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PipeStoreApp());
}

class PipeStoreApp extends StatelessWidget {
  const PipeStoreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SAARI OIL FIELD SERVICES PIPE LINE',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0A2540),
          primary: const Color(0xFF0A2540),
          secondary: const Color(0xFFF25F22),
          surface: const Color(0xFFF8FAFC),
        ),
      ),
      home: const MainInventoryScreen(),
    );
  }
}

class MainInventoryScreen extends StatefulWidget {
  const MainInventoryScreen({super.key});
  @override
  State<MainInventoryScreen> createState() => _MainInventoryScreenState();
}

class _MainInventoryScreenState extends State<MainInventoryScreen> {
  // App Guard / Login State
  bool _isDataLoaded = false;
  bool _isAppUnlocked = false;
  bool _obscureLoginPin = true;
  String _loginError = '';
  final TextEditingController _loginPinCtrl = TextEditingController();

  int _navIndex = 0;
  List<Map<String, dynamic>> transactions = [];
  List<String> deletedTxIds = [];

  // Recycle Bin & Edit Audit Logs
  List<Map<String, dynamic>> recycleBin = [];
  List<Map<String, dynamic>> editAuditLogs = [];

  // Tombstone lists for deleted locations, JPs & categories
  List<String> deletedLocations = [];
  List<String> deletedJpNames = [];
  List<String> deletedCategories = [];

  List<String> receivingLocations = ['Main Yard Receiving', 'Warehouse Gate 1', 'Bay 4 Discharge'];
  List<String> issueLocations = ['Yard 1', 'Yard 2', 'Warehouse A', 'Main Site Line'];
  List<String> jpNames = ['JP-Alpha', 'JP-Beta', 'JP-North', 'JP-Pipeline-01'];

  // Dynamic Categories (User can Add / Edit / Delete in Settings)
  List<String> categories = [
    'Bare Pipe',
    'Bare Bend',
    'Painting Bend',
    'Painting Pipe',
    '3LPP Pipe',
    '3LPP Bend',
    'Spool',
    'Cut Piece',
    'Elbow',
    'Reducer',
    'Flange',
  ];
  List<String> classCategories = ['Elbow', 'Reducer', 'Flange'];
  List<String> meterCategories = ['Cut Piece'];

  List<String> pinnedLocations = [];
  List<String> pinnedJpNames = [];
  List<String> pinnedCategories = ['Bare Pipe'];

  String _securityPin = '1234';
  String _firebaseUrl = '';
  String _cloudStoreId = 'store_main';
  bool _isSyncing = false;
  String _lastSyncStatus = 'Not Synced';
  bool _isSettingsUnlocked = false;
  String _appDirPath = '';

  final List<String> coatingOptions = ['Internal Coated', 'Without Internal Coating'];
  String _stockSearchQuery = '';
  String _historySearchQuery = '';
  String _historyTypeFilter = 'ALL';
  String _historyCoatingFilter = 'ALL';

  DateTime? _historyStartDate;
  DateTime? _historyEndDate;
  String? _highlightedTxId;
  String? _selectedSummaryCategory;

  // Persistent Form State (Not lost during background sync)
  String _formCat = 'Bare Pipe';
  String _formCoat = 'Internal Coated';
  DateTime _formDate = DateTime.now();
  String _formRLoc = 'Main Yard Receiving';
  String _formILoc = 'Yard 1';
  String _formJp = 'JP-Alpha';
  List<Map<String, dynamic>> _spoolComponents = [];

  // Stable Form Controllers
  final TextEditingController _formSizeCtrl = TextEditingController();
  final TextEditingController _formGradeCtrl = TextEditingController();
  final TextEditingController _formSchCtrl = TextEditingController();
  final TextEditingController _formQtyCtrl = TextEditingController();
  final TextEditingController _formMetersCtrl = TextEditingController();
  final TextEditingController _formPersonCtrl = TextEditingController();
  final TextEditingController _formRemarksCtrl = TextEditingController();

  // Settings Controllers
  final TextEditingController _rLocInputCtrl = TextEditingController();
  final TextEditingController _iLocInputCtrl = TextEditingController();
  final TextEditingController _jpInputCtrl = TextEditingController();
  final TextEditingController _catInputCtrl = TextEditingController();
  final TextEditingController _restoreTextCtrl = TextEditingController();
  final TextEditingController _firebaseUrlCtrl = TextEditingController();
  final TextEditingController _cloudIdCtrl = TextEditingController();
  bool _newCatIsClass = false;
  bool _newCatIsMeter = false;

  @override
  void initState() {
    super.initState();
    _firebaseUrlCtrl.text = _firebaseUrl;
    _cloudIdCtrl.text = _cloudStoreId;
    _loadData().then((_) {
      if (mounted) {
        setState(() => _isDataLoaded = true);
      }
      _resetFormDefaults();
      _checkAndRunDailyAutoBackup();
      _cacheCompanyLogo();
      if (_firebaseUrl.isNotEmpty) _syncWithCloud(silent: true);
    });
  }

  @override
  void dispose() {
    _loginPinCtrl.dispose();
    _formSizeCtrl.dispose();
    _formGradeCtrl.dispose();
    _formSchCtrl.dispose();
    _formQtyCtrl.dispose();
    _formMetersCtrl.dispose();
    _formPersonCtrl.dispose();
    _formRemarksCtrl.dispose();
    _rLocInputCtrl.dispose();
    _iLocInputCtrl.dispose();
    _jpInputCtrl.dispose();
    _catInputCtrl.dispose();
    _restoreTextCtrl.dispose();
    _firebaseUrlCtrl.dispose();
    _cloudIdCtrl.dispose();
    super.dispose();
  }

  void _clearFormInputs() {
    _formSizeCtrl.clear();
    _formGradeCtrl.clear();
    _formSchCtrl.clear();
    _formQtyCtrl.clear();
    _formMetersCtrl.clear();
    _formPersonCtrl.clear();
    _formRemarksCtrl.clear();
    _spoolComponents.clear();
  }

  void _resetFormDefaults() {
    final sortedCats = _getSortedList(categories, pinnedCategories);
    _formCat = (pinnedCategories.isNotEmpty && categories.contains(pinnedCategories.first))
        ? pinnedCategories.first
        : (sortedCats.isNotEmpty ? sortedCats.first : 'Bare Pipe');
    _formCoat = coatingOptions.first;
    _formDate = DateTime.now();

    final sortedRecLocs = _getSortedList(receivingLocations, pinnedLocations);
    final sortedIssLocs = _getSortedList(issueLocations, pinnedLocations);
    final sortedJps = _getSortedList(jpNames, pinnedJpNames);

    _formRLoc = sortedRecLocs.isNotEmpty ? sortedRecLocs.first : 'Yard Receiving';
    _formILoc = sortedIssLocs.isNotEmpty ? sortedIssLocs.first : 'Yard 1';
    _formJp = sortedJps.isNotEmpty ? sortedJps.first : 'JP-1';
  }

  bool _isClassCategory(String cat) => classCategories.contains(cat);
  bool _isMeterCategory(String cat) => meterCategories.contains(cat);

  Future<File> _getFile() async {
    final dir = await getApplicationDocumentsDirectory();
    _appDirPath = dir.path;
    return File('${dir.path}/pipe_inventory_master.json');
  }

  Future<void> _loadData() async {
    try {
      final file = await _getFile();
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString());
        if (!mounted) return;
        setState(() {
          transactions = List<Map<String, dynamic>>.from(data['transactions'] ?? []);
          if (data['deletedTxIds'] != null) deletedTxIds = List<String>.from(data['deletedTxIds']);
          if (data['recycleBin'] != null) recycleBin = List<Map<String, dynamic>>.from(data['recycleBin']);
          if (data['editAuditLogs'] != null) editAuditLogs = List<Map<String, dynamic>>.from(data['editAuditLogs']);
          if (data['deletedLocations'] != null) deletedLocations = List<String>.from(data['deletedLocations']);
          if (data['deletedJpNames'] != null) deletedJpNames = List<String>.from(data['deletedJpNames']);
          if (data['deletedCategories'] != null) deletedCategories = List<String>.from(data['deletedCategories']);
          if (data['receivingLocations'] != null) receivingLocations = List<String>.from(data['receivingLocations']);
          if (data['issueLocations'] != null) issueLocations = List<String>.from(data['issueLocations']);
          if (data['jpNames'] != null) jpNames = List<String>.from(data['jpNames']);

          if (data['categories'] != null) {
            categories = List<String>.from(data['categories']).toSet().toList();
          }
          if (data['classCategories'] != null) {
            classCategories = List<String>.from(data['classCategories']).toSet().toList();
          }
          if (data['meterCategories'] != null) {
            meterCategories = List<String>.from(data['meterCategories']).toSet().toList();
          }

          // Ensure Reducer & Spool exist on upgrade from v5.0
          if (!categories.contains('Reducer') && !deletedCategories.contains('Reducer')) {
            final idx = categories.indexOf('Elbow');
            if (idx != -1) {
              categories.insert(idx + 1, 'Reducer');
            } else {
              categories.add('Reducer');
            }
          }
          if (!categories.contains('Spool')) {
            categories.add('Spool');
          }
          categories.removeWhere((c) => c != 'Spool' && deletedCategories.contains(c));

          if (data['pinnedLocations'] != null) pinnedLocations = List<String>.from(data['pinnedLocations']);
          if (data['pinnedJpNames'] != null) pinnedJpNames = List<String>.from(data['pinnedJpNames']);
          if (data['pinnedCategories'] != null) pinnedCategories = List<String>.from(data['pinnedCategories']);
          if (data['securityPin'] != null) _securityPin = data['securityPin'].toString();
          if (data['firebaseUrl'] != null) {
            _firebaseUrl = data['firebaseUrl'].toString();
            _firebaseUrlCtrl.text = _firebaseUrl;
          }
          if (data['cloudStoreId'] != null) {
            _cloudStoreId = data['cloudStoreId'].toString();
            _cloudIdCtrl.text = _cloudStoreId;
          }

          receivingLocations.removeWhere((l) => deletedLocations.contains(l));
          issueLocations.removeWhere((l) => deletedLocations.contains(l));
          jpNames.removeWhere((j) => deletedJpNames.contains(j));
        });
      }
    } catch (_) {}
  }

  Future<void> _saveData() async {
    try {
      final file = await _getFile();
      await file.writeAsString(jsonEncode({
        'version': '6.0',
        'updatedAt': DateTime.now().toIso8601String(),
        'transactions': transactions,
        'deletedTxIds': deletedTxIds,
        'recycleBin': recycleBin,
        'editAuditLogs': editAuditLogs,
        'deletedLocations': deletedLocations,
        'deletedJpNames': deletedJpNames,
        'deletedCategories': deletedCategories,
        'receivingLocations': receivingLocations,
        'issueLocations': issueLocations,
        'jpNames': jpNames,
        'categories': categories,
        'classCategories': classCategories,
        'meterCategories': meterCategories,
        'pinnedLocations': pinnedLocations,
        'pinnedJpNames': pinnedJpNames,
        'pinnedCategories': pinnedCategories,
        'securityPin': _securityPin,
        'firebaseUrl': _firebaseUrl,
        'cloudStoreId': _cloudStoreId,
      }));
    } catch (_) {}
  }

  Future<void> _cacheCompanyLogo() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final logoFile = File('${dir.path}/saari_logo.png');
      if (!await logoFile.exists()) {
        final res = await http
            .get(Uri.parse('https://raw.githubusercontent.com/abrarch6548-pixel/pipe-inventory/main/logo-updated.png'))
            .timeout(const Duration(seconds: 8));
        if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
          await logoFile.writeAsBytes(res.bodyBytes);
          if (mounted) setState(() {});
        }
      }
    } catch (_) {}
  }

  Future<void> _checkAndRunDailyAutoBackup() async {
    try {
      final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final dir = await getApplicationDocumentsDirectory();
      final backupDir = Directory('${dir.path}/Daily_Backups');
      if (!await backupDir.exists()) await backupDir.create(recursive: true);
      final todayFile = File('${backupDir.path}/auto_backup_$todayStr.json');
      if (!await todayFile.exists() && transactions.isNotEmpty) {
        await todayFile.writeAsString(jsonEncode({
          'backupDate': todayStr,
          'createdAt': DateTime.now().toIso8601String(),
          'transactions': transactions,
          'recycleBin': recycleBin,
          'editAuditLogs': editAuditLogs,
          'receivingLocations': receivingLocations,
          'issueLocations': issueLocations,
          'jpNames': jpNames,
          'categories': categories,
          'classCategories': classCategories,
          'meterCategories': meterCategories,
        }));
      }
    } catch (_) {}
  }

  String _norm(dynamic s) =>
      (s ?? '').toString().replaceAll('"', '').replaceAll("'", '').replaceAll(' ', '').trim().toLowerCase();

  bool _matchStrict(Map<String, dynamic> t, String size, String grade, String schOrClass, String coat) {
    return _norm(t['pipeSize']) == _norm(size) &&
        _norm(t['pipeGrade']) == _norm(grade) &&
        _norm(t['pipeSch'] ?? t['itemClass']) == _norm(schOrClass) &&
        _norm(t['internalCoating']) == _norm(coat);
  }

  void _applyIssueStockDeduction(
    Map<String, Map<String, double>> stocks,
    String cat,
    double q,
    double m,
  ) {
    stocks.putIfAbsent(cat, () => {'qty': 0.0, 'meters': 0.0});
    if (cat == 'Painting Pipe') {
      double ready = stocks['Painting Pipe']!['qty']!;
      if (ready >= q) {
        stocks['Painting Pipe']!['qty'] = ready - q;
      } else {
        double rem = q - ready;
        stocks['Painting Pipe']!['qty'] = 0;
        stocks.putIfAbsent('Bare Pipe', () => {'qty': 0.0, 'meters': 0.0});
        stocks['Bare Pipe']!['qty'] = (stocks['Bare Pipe']!['qty'] ?? 0) - rem;
      }
    } else if (cat == 'Painting Bend') {
      double ready = stocks['Painting Bend']!['qty']!;
      if (ready >= q) {
        stocks['Painting Bend']!['qty'] = ready - q;
      } else {
        double rem = q - ready;
        stocks['Painting Bend']!['qty'] = 0;
        stocks.putIfAbsent('Bare Bend', () => {'qty': 0.0, 'meters': 0.0});
        stocks['Bare Bend']!['qty'] = (stocks['Bare Bend']!['qty'] ?? 0) - rem;
      }
    } else {
      stocks[cat]!['qty'] = stocks[cat]!['qty']! - q;
      stocks[cat]!['meters'] = stocks[cat]!['meters']! - m;
    }
  }

  Map<String, Map<String, double>> _calculateSpecStocks(
    String size,
    String grade,
    String schOrClass,
    String coating, {
    String? excludeTxId,
  }) {
    final Map<String, Map<String, double>> stocks = {
      for (var c in categories) c: {'qty': 0.0, 'meters': 0.0}
    };

    for (var t in transactions) {
      if (excludeTxId != null && t['id'] == excludeTxId) continue;

      final cat = (t['category'] ?? '').toString();
      final type = (t['type'] ?? '').toString();

      // Fabricated Spool ISSUE deducts its welded components, NOT Spool stock
      if (cat == 'Spool' && type == 'ISSUE' && t['isSpoolFabricated'] == true) {
        final comps = List<Map<String, dynamic>>.from(t['spoolComponents'] ?? []);
        for (var comp in comps) {
          if (_matchStrict(comp, size, grade, schOrClass, coating)) {
            double cq = (comp['quantity'] as num?)?.toDouble() ?? 0.0;
            double cm = (comp['lengthMeters'] as num?)?.toDouble() ?? 0.0;
            final cCat = (comp['category'] ?? '').toString();
            _applyIssueStockDeduction(stocks, cCat, cq, cm);
          }
        }
        continue;
      }

      if (_matchStrict(t, size, grade, schOrClass, coating)) {
        double q = (t['quantity'] as num?)?.toDouble() ?? 0.0;
        double m = (t['lengthMeters'] as num?)?.toDouble() ?? 0.0;

        stocks.putIfAbsent(cat, () => {'qty': 0.0, 'meters': 0.0});

        if (type == 'RECEIVE' || type == 'RETURN') {
          stocks[cat]!['qty'] = stocks[cat]!['qty']! + q;
          stocks[cat]!['meters'] = stocks[cat]!['meters']! + m;
        } else if (type == 'ISSUE') {
          _applyIssueStockDeduction(stocks, cat, q, m);
        }
      }
    }
    return stocks;
  }

  double _getPhysicalStockQty(String size, String grade, String schOrClass, String cat, String coating, {String? excludeTxId}) {
    if (size.trim().isEmpty || grade.trim().isEmpty) return 0.0;
    return _calculateSpecStocks(size, grade, schOrClass, coating, excludeTxId: excludeTxId)[cat]?['qty'] ?? 0.0;
  }

  double _getPhysicalStockMeters(String size, String grade, String schOrClass, String cat, String coating, {String? excludeTxId}) {
    if (size.trim().isEmpty || grade.trim().isEmpty) return 0.0;
    return _calculateSpecStocks(size, grade, schOrClass, coating, excludeTxId: excludeTxId)[cat]?['meters'] ?? 0.0;
  }

  double _getTotalAvailableToIssue(String size, String grade, String schOrClass, String cat, String coating, {String? excludeTxId}) {
    if (size.trim().isEmpty || grade.trim().isEmpty) return 0.0;
    final spec = _calculateSpecStocks(size, grade, schOrClass, coating, excludeTxId: excludeTxId);
    if (cat == 'Painting Pipe') {
      final ready = spec['Painting Pipe']?['qty'] ?? 0.0;
      final bare = spec['Bare Pipe']?['qty'] ?? 0.0;
      return ready + (bare > 0 ? bare : 0.0);
    } else if (cat == 'Painting Bend') {
      final ready = spec['Painting Bend']?['qty'] ?? 0.0;
      final bare = spec['Bare Bend']?['qty'] ?? 0.0;
      return ready + (bare > 0 ? bare : 0.0);
    }
    return spec[cat]?['qty'] ?? 0.0;
  }

  // Normalized Spec Map - Prevents double/triple stock display caused by 6'' vs 6" or X52 vs x52
  Map<String, Map<String, String>> _getNormalizedSpecMap() {
    final specMap = <String, Map<String, String>>{};
    void addSpec(dynamic rawS, dynamic rawG, dynamic rawSch) {
      final s = (rawS ?? '').toString().trim();
      final g = (rawG ?? '').toString().trim();
      final sch = (rawSch ?? '').toString().trim();
      if (s.isEmpty && g.isEmpty && sch.isEmpty) return;
      final key = '${_norm(s)}|${_norm(g)}|${_norm(sch)}';
      specMap.putIfAbsent(key, () => {'size': s, 'grade': g, 'sch': sch});
    }

    for (var t in transactions) {
      addSpec(t['pipeSize'], t['pipeGrade'], t['pipeSch'] ?? t['itemClass']);
      if (t['spoolComponents'] is List) {
        for (var c in (t['spoolComponents'] as List)) {
          if (c is Map) {
            addSpec(c['pipeSize'], c['pipeGrade'], c['pipeSch'] ?? c['itemClass']);
          }
        }
      }
    }
    return specMap;
  }

  List<Map<String, dynamic>> _getAvailableStockOptionsForCategory(String cat, {String? excludeTxId}) {
    final List<Map<String, dynamic>> options = [];
    final specMap = _getNormalizedSpecMap();
    for (var spec in specMap.values) {
      final s = spec['size']!;
      final g = spec['grade']!;
      final sch = spec['sch']!;
      for (var coat in coatingOptions) {
        final avail = _getTotalAvailableToIssue(s, g, sch, cat, coat, excludeTxId: excludeTxId);
        if (avail > 0) {
          final meters = _getPhysicalStockMeters(s, g, sch, cat, coat, excludeTxId: excludeTxId);
          options.add({
            'size': s,
            'grade': g,
            'sch': sch,
            'coating': coat,
            'availQty': avail,
            'availMeters': meters,
          });
        }
      }
    }
    return options;
  }

  List<String> _getSortedList(List<String> allItems, List<String> pinnedItems) {
    final list = List<String>.from(allItems);
    list.sort((a, b) {
      final aPin = pinnedItems.contains(a);
      final bPin = pinnedItems.contains(b);
      if (aPin && !bPin) return -1;
      if (!aPin && bPin) return 1;
      return a.compareTo(b);
    });
    return list;
  }

  String _formatSpoolComponentsSummary(List comps) {
    if (comps.isEmpty) return '';
    return comps.map((c) {
      final cCat = c['category'] ?? '';
      final cSize = c['pipeSize'] ?? '';
      final cGrade = c['pipeGrade'] ?? '';
      final cSch = c['pipeSch'] ?? c['itemClass'] ?? '';
      final cQty = c['quantity'] ?? 0;
      final cM = (c['lengthMeters'] ?? 0) > 0 ? ' (${c['lengthMeters']}m)' : '';
      return '$cCat [$cSize | $cGrade | $cSch]: $cQty Pcs$cM';
    }).join(' ; ');
  }

  Future<void> _exportDocument({
    required String reportType,
    required String format,
    List<Map<String, dynamic>>? customList,
  }) async {
    final nowStr = DateFormat('yyyy-MM-dd_HH-mm').format(DateTime.now());
    final printDate = DateFormat('yyyy-MM-dd hh:mm a').format(DateTime.now());
    final isPdf = format == 'PDF';
    final dir = await getApplicationDocumentsDirectory();

    if (!isPdf) {
      final StringBuffer excel = StringBuffer();
      excel.write('\uFEFF');
      excel.writeln('SAARI OIL FIELD SERVICES PIPE LINE');
      excel.writeln('Material Inventory Report - $reportType');
      excel.writeln('Date: $printDate\n');

      if (reportType == 'STOCK') {
        excel.writeln('Category,Size,Grade,SCH / Class,Coating,In-Store Balance Qty (Pcs),Length (Meters),Stock Nature');
        final specMap = _getNormalizedSpecMap();
        for (var cat in categories) {
          for (var spec in specMap.values) {
            final s = spec['size']!;
            final g = spec['grade']!;
            final sch = spec['sch']!;
            for (var coat in coatingOptions) {
              double qty = _getPhysicalStockQty(s, g, sch, cat, coat);
              double meters = _getPhysicalStockMeters(s, g, sch, cat, coat);
              if (qty > 0 || meters > 0) {
                String note = (cat == 'Painting Pipe' || cat == 'Painting Bend') ? 'Ready in Yard' : 'Physical Stock';
                excel.writeln('"$cat","$s","$g","$sch","$coat",$qty,${meters > 0 ? meters : "-"},"$note"');
              }
            }
          }
        }
      } else {
        final list = customList ?? transactions.reversed.toList();
        excel.writeln('Type,Date,Category,Size,Grade,SCH / Class,Coating,Quantity (Pcs),Length (Meters),Location / Person,JP Name,Spool Components,Remarks');
        for (var t in list) {
          if (reportType == 'RECEIVE' && t['type'] != 'RECEIVE') continue;
          if (reportType == 'ISSUE' && t['type'] != 'ISSUE') continue;
          if (reportType == 'RETURN' && t['type'] != 'RETURN') continue;

          final compText = (t['spoolComponents'] is List) ? _formatSpoolComponentsSummary(t['spoolComponents'] as List) : '';

          excel.writeln(
              '"${t['type'] ?? ''}","${t['date'] ?? ''}","${t['category'] ?? ''}","${t['pipeSize'] ?? ''}","${t['pipeGrade'] ?? ''}","${t['pipeSch'] ?? t['itemClass'] ?? ''}","${t['internalCoating'] ?? ''}",${t['quantity'] ?? 0},${(t['lengthMeters'] ?? 0) > 0 ? t['lengthMeters'] : "-"},"${(t['entity'] ?? t['location'] ?? '').toString().replaceAll('"', '""')}","${(t['jpName'] ?? '').toString().replaceAll('"', '""')}","${compText.replaceAll('"', '""')}","${(t['remarks'] ?? '').toString().replaceAll('"', '""')}"');
        }
      }

      final fileName = 'SOFS_${reportType}_$nowStr.csv';
      final file = File('${dir.path}/$fileName');
      await file.writeAsString(excel.toString());

      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Row(children: [Icon(Icons.table_chart, color: Colors.green), SizedBox(width: 8), Text('Worksheet Ready!')]),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Report file save ho gayi:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                SelectableText(file.path, style: const TextStyle(fontSize: 11, color: Colors.blueGrey)),
              ],
            ),
            actions: [
              TextButton.icon(
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('Copy CSV Data'),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: excel.toString()));
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CSV Data clipboard mein copy ho gaya!')));
                },
              ),
              ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
            ],
          ),
        );
      }
    } else {
      final StringBuffer html = StringBuffer();
      html.writeln('''<!DOCTYPE html><html><head><meta charset="utf-8">
      <title>SOFS - Material Report</title>
      <style>
        body { font-family: 'Segoe UI', Arial, sans-serif; margin: 25px; color: #0f172a; }
        .head { border-bottom: 3px solid #0A2540; padding-bottom: 10px; margin-bottom: 15px; display: flex; justify-content: space-between; }
        .logo-title { color: #0A2540; font-size: 22px; font-weight: 900; }
        .logo-sub { color: #F25F22; font-size: 12px; font-weight: bold; }
        table { width: 100%; border-collapse: collapse; margin-top: 10px; font-size: 12px; }
        th { background: #0A2540; color: white; padding: 8px; text-align: left; }
        td { padding: 8px; border-bottom: 1px solid #e2e8f0; }
        tr:nth-child(even) { background: #f8fafc; }
        .btn { background: #0A2540; color: white; border: none; padding: 8px 18px; font-weight: bold; border-radius: 4px; cursor: pointer; margin-bottom: 15px; }
        @media print { .no-print { display: none; } body { margin: 0; } }
      </style></head><body>
      <div class="no-print"><button class="btn" onclick="window.print()">Print / Save as PDF</button></div>
      <div class="head">
        <div><div class="logo-title">SAARI OIL FIELD SERVICES</div><div class="logo-sub">MATERIAL CONTROL & PIPELINE LOGISTICS</div></div>
        <div style="text-align:right;font-size:11px;color:#64748b;">Report: <b>$reportType</b><br>Date: $printDate</div>
      </div>''');

      if (reportType == 'STOCK') {
        html.writeln('<table><thead><tr><th>Category</th><th>Size</th><th>Grade</th><th>SCH/Class</th><th>Coating</th><th>In-Yard Qty</th><th>Meters</th><th>Status</th></tr></thead><tbody>');
        final specMap = _getNormalizedSpecMap();
        for (var cat in categories) {
          for (var spec in specMap.values) {
            final s = spec['size']!;
            final g = spec['grade']!;
            final sch = spec['sch']!;
            for (var coat in coatingOptions) {
              double qty = _getPhysicalStockQty(s, g, sch, cat, coat);
              double meters = _getPhysicalStockMeters(s, g, sch, cat, coat);
              if (qty > 0 || meters > 0) {
                String note = (cat == 'Painting Pipe' || cat == 'Painting Bend') ? 'Ready in Yard' : 'Physical Stock';
                html.writeln('<tr><td><b>$cat</b></td><td>$s</td><td>$g</td><td>$sch</td><td>$coat</td><td><b>$qty Pcs</b></td><td>${meters > 0 ? "$meters m" : "-"}</td><td>$note</td></tr>');
              }
            }
          }
        }
      } else {
        final list = customList ?? transactions.reversed.toList();
        html.writeln('<table><thead><tr><th>Type</th><th>Date</th><th>Category</th><th>Size</th><th>Grade</th><th>SCH/Class</th><th>Coating</th><th>Qty</th><th>Meters</th><th>Location/Person</th><th>JP</th><th>Spool / Remarks</th></tr></thead><tbody>');
        for (var t in list) {
          if (reportType == 'RECEIVE' && t['type'] != 'RECEIVE') continue;
          if (reportType == 'ISSUE' && t['type'] != 'ISSUE') continue;
          if (reportType == 'RETURN' && t['type'] != 'RETURN') continue;

          final compText = (t['spoolComponents'] is List) ? _formatSpoolComponentsSummary(t['spoolComponents'] as List) : '';
          final remText = [
            if (compText.isNotEmpty) '<b>Welded:</b> $compText',
            if ((t['remarks'] ?? '').toString().isNotEmpty) '${t['remarks']}',
          ].join('<br>');

          html.writeln(
              '<tr><td><b>${t['type']}</b></td><td>${t['date']}</td><td>${t['category']}</td><td>${t['pipeSize']}</td><td>${t['pipeGrade']}</td><td>${t['pipeSch'] ?? t['itemClass'] ?? ''}</td><td>${t['internalCoating']}</td><td><b>${t['quantity']}</b></td><td>${(t['lengthMeters'] ?? 0) > 0 ? "${t['lengthMeters']}m" : "-"}</td><td>${t['entity'] ?? t['location'] ?? ''}</td><td>${t['jpName'] ?? ''}</td><td>$remText</td></tr>');
        }
      }
      html.writeln('</tbody></table></body></html>');

      final file = File('${dir.path}/SOFS_${reportType}_$nowStr.html');
      await file.writeAsString(html.toString());

      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Row(children: [Icon(Icons.picture_as_pdf, color: Colors.red), SizedBox(width: 8), Text('Printable PDF Ready!')]),
            content: SelectableText('File saved at:\n${file.path}\n\nBrowser mein open kar ke Print / Save as PDF karein.'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
          ),
        );
      }
    }
  }

  void _showExportChoiceDialog(String reportType, {List<Map<String, dynamic>>? customList}) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Export $reportType Report', style: const TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('Select file format:'),
        actions: [
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade800),
            icon: const Icon(Icons.table_chart, color: Colors.white, size: 18),
            label: const Text('Excel Sheet', style: TextStyle(color: Colors.white)),
            onPressed: () {
              Navigator.pop(ctx);
              _exportDocument(reportType: reportType, format: 'EXCEL', customList: customList);
            },
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade800),
            icon: const Icon(Icons.picture_as_pdf, color: Colors.white, size: 18),
            label: const Text('Printable PDF', style: TextStyle(color: Colors.white)),
            onPressed: () {
              Navigator.pop(ctx);
              _exportDocument(reportType: reportType, format: 'PDF', customList: customList);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _syncWithCloud({bool silent = false}) async {
    if (_isSyncing) return;
    if (_firebaseUrl.trim().isEmpty) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pehle Settings mein Firebase URL daalein!')));
      }
      return;
    }

    setState(() => _isSyncing = true);
    try {
      String baseUrl = _firebaseUrl.trim();
      if (!baseUrl.startsWith('http')) baseUrl = 'https://$baseUrl';
      if (baseUrl.endsWith('/')) baseUrl = baseUrl.substring(0, baseUrl.length - 1);

      final syncUri = Uri.parse('$baseUrl/$_cloudStoreId.json');
      final res = await http.get(syncUri).timeout(const Duration(seconds: 10));

      if (res.statusCode == 200 && res.body != 'null' && res.body.isNotEmpty) {
        final remoteData = jsonDecode(res.body);
        if (remoteData is Map) {
          final remoteDeleted = List<String>.from(remoteData['deletedTxIds'] ?? []);

          final localActiveIds = transactions.map((t) => t['id'].toString()).toSet();
          final allDeleted = {...deletedTxIds, ...remoteDeleted}
              .where((id) => !localActiveIds.contains(id))
              .toList();
          deletedTxIds = allDeleted;

          final remoteDeletedLocs = List<String>.from(remoteData['deletedLocations'] ?? []);
          deletedLocations = {...deletedLocations, ...remoteDeletedLocs}.toList();

          final remoteDeletedJps = List<String>.from(remoteData['deletedJpNames'] ?? []);
          deletedJpNames = {...deletedJpNames, ...remoteDeletedJps}.toList();

          final remoteDeletedCats = List<String>.from(remoteData['deletedCategories'] ?? []);
          deletedCategories = {...deletedCategories, ...remoteDeletedCats}
              .where((c) => !categories.contains(c))
              .toList();

          final remoteTx = List<Map<String, dynamic>>.from(remoteData['transactions'] ?? []);
          remoteTx.removeWhere((rt) => allDeleted.contains(rt['id']));

          final localMap = {for (var t in transactions) t['id']: t};
          localMap.removeWhere((id, t) => allDeleted.contains(id));

          for (var rt in remoteTx) {
            final id = rt['id'];
            if (!localMap.containsKey(id)) {
              localMap[id] = rt;
            } else {
              final localTime = DateTime.tryParse(localMap[id]!['updatedAt'] ?? '') ?? DateTime(2000);
              final remoteTime = DateTime.tryParse(rt['updatedAt'] ?? '') ?? DateTime(2000);
              if (remoteTime.isAfter(localTime)) {
                localMap[id] = rt;
              }
            }
          }

          List<String> combinedRec = {...receivingLocations, ...List<String>.from(remoteData['receivingLocations'] ?? [])}.toList();
          combinedRec.removeWhere((l) => deletedLocations.contains(l));

          List<String> combinedIss = {...issueLocations, ...List<String>.from(remoteData['issueLocations'] ?? [])}.toList();
          combinedIss.removeWhere((l) => deletedLocations.contains(l));

          List<String> combinedJp = {...jpNames, ...List<String>.from(remoteData['jpNames'] ?? [])}.toList();
          combinedJp.removeWhere((j) => deletedJpNames.contains(j));

          List<String> combinedCats = {...categories, ...List<String>.from(remoteData['categories'] ?? [])}.toList();
          combinedCats.removeWhere((c) => c != 'Spool' && deletedCategories.contains(c));

          List<String> combinedClassCats = {...classCategories, ...List<String>.from(remoteData['classCategories'] ?? [])}.toList();
          List<String> combinedMeterCats = {...meterCategories, ...List<String>.from(remoteData['meterCategories'] ?? [])}.toList();

          if (mounted) {
            setState(() {
              transactions = localMap.values.toList();
              receivingLocations = combinedRec;
              issueLocations = combinedIss;
              jpNames = combinedJp;
              categories = combinedCats;
              classCategories = combinedClassCats;
              meterCategories = combinedMeterCats;
            });
          }
        }
      }

      await http
          .put(
            syncUri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'updatedAt': DateTime.now().toIso8601String(),
              'transactions': transactions,
              'deletedTxIds': deletedTxIds,
              'deletedLocations': deletedLocations,
              'deletedJpNames': deletedJpNames,
              'deletedCategories': deletedCategories,
              'receivingLocations': receivingLocations,
              'issueLocations': issueLocations,
              'jpNames': jpNames,
              'categories': categories,
              'classCategories': classCategories,
              'meterCategories': meterCategories,
            }),
          )
          .timeout(const Duration(seconds: 10));

      await _saveData();
      if (mounted) {
        setState(() => _lastSyncStatus = 'Synced at ${DateFormat('hh:mm a').format(DateTime.now())}');
        if (!silent) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(backgroundColor: Colors.green.shade800, content: Text('Cloud Sync Complete! (${transactions.length} entries)')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _lastSyncStatus = 'Sync Error');
        if (!silent) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(backgroundColor: Colors.red.shade800, content: Text('Sync Error: $e')),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<bool> _authenticateAction(String title) async {
    final pinResult = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final pinCtrl = TextEditingController();
        String errorMsg = '';
        return StatefulBuilder(
          builder: (context, setDState) => AlertDialog(
            title: Row(children: [
              const Icon(Icons.lock, color: Color(0xFF0A2540)),
              const SizedBox(width: 8),
              Expanded(child: Text('PIN - $title', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold))),
            ]),
            content: TextField(
              controller: pinCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Master PIN',
                errorText: errorMsg.isNotEmpty ? errorMsg : null,
                border: const OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540)),
                onPressed: () {
                  if (pinCtrl.text.trim() == _securityPin.trim()) {
                    Navigator.pop(ctx, true);
                  } else {
                    setDState(() => errorMsg = 'Incorrect PIN!');
                  }
                },
                child: const Text('OK', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
      },
    );
    return pinResult ?? false;
  }

  // Spool Component Picker Dialog
  Future<Map<String, dynamic>?> _showAddSpoolComponentDialog({
    required List<Map<String, dynamic>> currentComponents,
    String? excludeTxId,
  }) async {
    final compCats = categories.where((c) => c != 'Spool').toList();
    // Put Cut Piece, Elbow, Reducer on top for speed
    compCats.sort((a, b) {
      const priority = ['Cut Piece', 'Elbow', 'Reducer', 'Flange'];
      final ia = priority.indexOf(a);
      final ib = priority.indexOf(b);
      if (ia != -1 && ib != -1) return ia.compareTo(ib);
      if (ia != -1) return -1;
      if (ib != -1) return 1;
      return a.compareTo(b);
    });

    String cCat = compCats.isNotEmpty ? compCats.first : 'Cut Piece';
    String cCoat = coatingOptions.first;
    final sizeCtrl = TextEditingController();
    final gradeCtrl = TextEditingController();
    final schCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');
    final metersCtrl = TextEditingController();
    int? selectedStockIdx;

    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDState) {
          final isClass = _isClassCategory(cCat);
          final isMeter = _isMeterCategory(cCat);
          final stockOptions = _getAvailableStockOptionsForCategory(cCat, excludeTxId: excludeTxId);

          final curSize = sizeCtrl.text.trim();
          final curGrade = gradeCtrl.text.trim();
          final curSch = schCtrl.text.trim();

          double alreadyUsedQty = 0.0;
          for (var existing in currentComponents) {
            if (existing['category'] == cCat && _matchStrict(existing, curSize, curGrade, curSch, cCoat)) {
              alreadyUsedQty += (existing['quantity'] as num?)?.toDouble() ?? 0.0;
            }
          }

          final rawAvail = _getTotalAvailableToIssue(curSize, curGrade, curSch, cCat, cCoat, excludeTxId: excludeTxId);
          final netAvail = rawAvail - alreadyUsedQty;
          final availMeters = _getPhysicalStockMeters(curSize, curGrade, curSch, cCat, cCoat, excludeTxId: excludeTxId);

          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.build_circle, color: Color(0xFFF25F22)),
                SizedBox(width: 8),
                Expanded(child: Text('Add Spool Component', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    value: cCat,
                    items: compCats.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13)))).toList(),
                    onChanged: (v) {
                      setDState(() {
                        cCat = v!;
                        selectedStockIdx = null;
                        sizeCtrl.clear();
                        gradeCtrl.clear();
                        schCtrl.clear();
                        metersCtrl.clear();
                      });
                    },
                    decoration: const InputDecoration(labelText: 'Component Category *', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  if (stockOptions.isNotEmpty) ...[
                    DropdownButtonFormField<int>(
                      value: selectedStockIdx,
                      isExpanded: true,
                      hint: const Text('Select from Available Stock...', style: TextStyle(fontSize: 12)),
                      items: List.generate(stockOptions.length, (i) {
                        final opt = stockOptions[i];
                        final mTxt = isMeter && opt['availMeters'] > 0 ? ' (${opt['availMeters']}m)' : '';
                        return DropdownMenuItem<int>(
                          value: i,
                          child: Text(
                            '${opt['size']} | ${opt['grade']} | ${opt['sch']} | ${opt['coating'] == 'Internal Coated' ? 'Coated' : 'Uncoated'} (${opt['availQty']} Pcs$mTxt)',
                            style: const TextStyle(fontSize: 11),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }),
                      onChanged: (idx) {
                        if (idx == null) return;
                        final opt = stockOptions[idx];
                        setDState(() {
                          selectedStockIdx = idx;
                          sizeCtrl.text = opt['size'];
                          gradeCtrl.text = opt['grade'];
                          schCtrl.text = opt['sch'];
                          cCoat = opt['coating'];
                        });
                      },
                      decoration: const InputDecoration(
                        labelText: 'Quick Pick from Stock',
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Color(0xFFF0F9FF),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(6)),
                      child: Text('Is category ($cCat) mein koi available stock nahi mila.', style: TextStyle(fontSize: 11, color: Colors.red.shade800)),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: sizeCtrl,
                          decoration: const InputDecoration(labelText: 'Size *', border: OutlineInputBorder()),
                          onChanged: (_) => setDState(() => selectedStockIdx = null),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: gradeCtrl,
                          decoration: const InputDecoration(labelText: 'Grade *', border: OutlineInputBorder()),
                          onChanged: (_) => setDState(() => selectedStockIdx = null),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: schCtrl,
                    decoration: InputDecoration(labelText: isClass ? 'Class / Rating *' : 'SCH *', border: const OutlineInputBorder()),
                    onChanged: (_) => setDState(() => selectedStockIdx = null),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: cCoat,
                    items: coatingOptions.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 12)))).toList(),
                    onChanged: (v) => setDState(() {
                      cCoat = v!;
                      selectedStockIdx = null;
                    }),
                    decoration: const InputDecoration(labelText: 'Coating *', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: netAvail > 0 ? Colors.green.shade50 : Colors.red.shade50,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Available in Stock: ${netAvail > 0 ? netAvail : 0} Pcs${isMeter ? " (${availMeters}m)" : ""}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: netAvail > 0 ? Colors.green.shade800 : Colors.red.shade800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: qtyCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Qty (Pcs) *', border: OutlineInputBorder()),
                        ),
                      ),
                      if (isMeter) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: metersCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Meters *', border: OutlineInputBorder()),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540)),
                onPressed: () {
                  final s = sizeCtrl.text.trim();
                  final g = gradeCtrl.text.trim();
                  final sch = schCtrl.text.trim();
                  final q = double.tryParse(qtyCtrl.text) ?? 0;
                  final m = double.tryParse(metersCtrl.text) ?? 0.0;

                  if (s.isEmpty || g.isEmpty || q <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Size, Grade aur valid Qty daalein!')));
                    return;
                  }
                  if (isMeter && m <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cut Piece ki length (Meters) daalein!')));
                    return;
                  }
                  if (q > netAvail) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: Colors.red, content: Text('Stock kam hai! Available: $netAvail Pcs')));
                    return;
                  }

                  Navigator.pop(ctx, {
                    'category': cCat,
                    'pipeSize': s,
                    'pipeGrade': g,
                    'pipeSch': sch,
                    'itemClass': isClass ? sch : '',
                    'internalCoating': cCoat,
                    'quantity': q,
                    'lengthMeters': isMeter ? m : 0.0,
                  });
                },
                child: const Text('Add Component', style: TextStyle(color: Colors.white)),
              ),
            ],
          );
        },
      ),
    );
  }

  void _editTransactionById(String id) async {
    final index = transactions.indexWhere((item) => item['id'] == id);
    if (index == -1) return;
    if (!await _authenticateAction('Edit Record')) return;

    final t = transactions[index];
    final String type = t['type'] ?? 'RECEIVE';
    final bool isIssue = (type == 'ISSUE');
    final bool isReceive = (type == 'RECEIVE');
    final bool isSpoolFab = (t['category'] == 'Spool' && isIssue && t['isSpoolFabricated'] == true);

    final sizeCtrl = TextEditingController(text: t['pipeSize'] ?? '');
    final gradeCtrl = TextEditingController(text: t['pipeGrade'] ?? '');
    final schCtrl = TextEditingController(text: t['pipeSch'] ?? t['itemClass'] ?? '');
    final qtyCtrl = TextEditingController(text: t['quantity']?.toString() ?? '1');
    final metersCtrl = TextEditingController(text: (t['lengthMeters'] ?? 0) > 0 ? t['lengthMeters'].toString() : '');
    final remarksCtrl = TextEditingController(text: t['remarks'] ?? '');

    final personCtrl = TextEditingController(text: isReceive ? '' : (t['entity'] ?? ''));
    String rLoc = isReceive ? (t['entity'] ?? (receivingLocations.isNotEmpty ? receivingLocations.first : 'Yard')) : '';
    String iLoc = isIssue ? (t['location'] ?? (issueLocations.isNotEmpty ? issueLocations.first : 'Yard 1')) : '';
    String jName = isIssue ? (t['jpName'] ?? (jpNames.isNotEmpty ? jpNames.first : 'JP-1')) : '';

    String cat = categories.contains(t['category']) ? t['category'] : categories.first;
    String coat = coatingOptions.contains(t['internalCoating']) ? t['internalCoating'] : coatingOptions.first;
    DateTime editDate = DateTime.tryParse(t['date'] ?? '') ?? DateTime.now();

    List<Map<String, dynamic>> editSpoolComps = isSpoolFab
        ? List<Map<String, dynamic>>.from((t['spoolComponents'] ?? []).map((e) => Map<String, dynamic>.from(e)))
        : [];

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDState) => AlertDialog(
          title: Text(isSpoolFab ? 'Edit Spool ISSUE Entry' : 'Edit $type Entry', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Date: ${DateFormat('yyyy-MM-dd').format(editDate)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    TextButton.icon(
                      icon: const Icon(Icons.calendar_month, size: 16),
                      label: const Text('Change'),
                      onPressed: () async {
                        final p = await showDatePicker(context: context, initialDate: editDate, firstDate: DateTime(2000), lastDate: DateTime(2100));
                        if (p != null) setDState(() => editDate = p);
                      },
                    ),
                  ],
                ),
                if (!isSpoolFab)
                  DropdownButtonFormField<String>(
                    value: cat,
                    items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                    onChanged: (v) => setDState(() => cat = v!),
                    decoration: const InputDecoration(labelText: 'Item Category'),
                  ),
                TextField(controller: sizeCtrl, decoration: InputDecoration(labelText: isSpoolFab ? 'Spool Size / Tag' : 'Size')),
                TextField(controller: gradeCtrl, decoration: const InputDecoration(labelText: 'Grade')),
                TextField(controller: schCtrl, decoration: InputDecoration(labelText: _isClassCategory(cat) ? 'Class' : 'SCH')),
                DropdownButtonFormField<String>(
                  value: coat,
                  items: coatingOptions.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) => setDState(() => coat = v!),
                  decoration: const InputDecoration(labelText: 'Coating'),
                ),
                TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: isSpoolFab ? 'Spool Qty (Pcs)' : 'Quantity (Pcs)')),
                if (_isMeterCategory(cat))
                  TextField(controller: metersCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Meters (Length)')),

                if (isSpoolFab) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.orange.shade300)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Welded Components:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                            TextButton.icon(
                              icon: const Icon(Icons.add_circle, size: 16),
                              label: const Text('Add', style: TextStyle(fontSize: 11)),
                              onPressed: () async {
                                final comp = await _showAddSpoolComponentDialog(currentComponents: editSpoolComps, excludeTxId: id);
                                if (comp != null) setDState(() => editSpoolComps.add(comp));
                              },
                            ),
                          ],
                        ),
                        ...List.generate(editSpoolComps.length, (cIdx) {
                          final c = editSpoolComps[cIdx];
                          final cm = (c['lengthMeters'] ?? 0) > 0 ? ' (${c['lengthMeters']}m)' : '';
                          return Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '• ${c['category']} ${c['pipeSize']} (${c['pipeGrade']}): ${c['quantity']} Pcs$cm',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 16, color: Colors.red),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () => setDState(() => editSpoolComps.removeAt(cIdx)),
                              ),
                            ],
                          );
                        }),
                      ],
                    ),
                  ),
                ],

                if (isReceive) ...[
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: receivingLocations.contains(rLoc) ? rLoc : (receivingLocations.isNotEmpty ? receivingLocations.first : null),
                    items: receivingLocations.map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
                    onChanged: (v) => setDState(() => rLoc = v ?? ''),
                    decoration: const InputDecoration(labelText: 'Receiving Location'),
                  ),
                ],
                if (isIssue) ...[
                  TextField(controller: personCtrl, decoration: const InputDecoration(labelText: 'Issued To (Person)')),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: issueLocations.contains(iLoc) ? iLoc : (issueLocations.isNotEmpty ? issueLocations.first : null),
                    items: issueLocations.map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
                    onChanged: (v) => setDState(() => iLoc = v ?? ''),
                    decoration: const InputDecoration(labelText: 'Destination Yard/Location'),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: jpNames.contains(jName) ? jName : (jpNames.isNotEmpty ? jpNames.first : null),
                    items: jpNames.map((j) => DropdownMenuItem(value: j, child: Text(j))).toList(),
                    onChanged: (v) => setDState(() => jName = v ?? ''),
                    decoration: const InputDecoration(labelText: 'JP Name'),
                  ),
                ],
                if (type == 'RETURN')
                  TextField(controller: personCtrl, decoration: const InputDecoration(labelText: 'Returned From (Site/Person)')),

                TextField(controller: remarksCtrl, decoration: const InputDecoration(labelText: 'Remarks')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540)),
              onPressed: () {
                final newQty = double.tryParse(qtyCtrl.text) ?? 0;
                if (newQty <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Quantity valid honi chahiye!')));
                  return;
                }
                if (isSpoolFab && editSpoolComps.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Spool mein kam az kam 1 component hona zaroori hai!')));
                  return;
                }

                // Validate stock if ISSUE
                if (isIssue && !isSpoolFab) {
                  final avail = _getTotalAvailableToIssue(sizeCtrl.text.trim(), gradeCtrl.text.trim(), schCtrl.text.trim(), cat, coat, excludeTxId: id);
                  if (newQty > avail) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: Colors.red, content: Text('Insufficient Stock! Available: $avail Pcs')));
                    return;
                  }
                } else if (isSpoolFab) {
                  final Map<String, double> reqMap = {};
                  final Map<String, Map<String, dynamic>> sampleMap = {};
                  for (var c in editSpoolComps) {
                    final k = '${c['category']}|${_norm(c['pipeSize'])}|${_norm(c['pipeGrade'])}|${_norm(c['pipeSch'])}|${_norm(c['internalCoating'])}';
                    reqMap[k] = (reqMap[k] ?? 0.0) + ((c['quantity'] as num?)?.toDouble() ?? 0.0);
                    sampleMap[k] = c;
                  }
                  for (var entry in reqMap.entries) {
                    final c = sampleMap[entry.key]!;
                    final avail = _getTotalAvailableToIssue(
                      c['pipeSize'] ?? '',
                      c['pipeGrade'] ?? '',
                      c['pipeSch'] ?? '',
                      c['category'] ?? '',
                      c['internalCoating'] ?? '',
                      excludeTxId: id,
                    );
                    if (entry.value > avail) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        backgroundColor: Colors.red,
                        content: Text('${c['category']} (${c['pipeSize']}) stock kam hai! Available: $avail'),
                      ));
                      return;
                    }
                  }
                }

                final oldTx = Map<String, dynamic>.from(transactions[index]);
                final newTx = {
                  ...transactions[index],
                  'date': DateFormat('yyyy-MM-dd').format(editDate),
                  'category': cat,
                  'pipeSize': sizeCtrl.text.trim(),
                  'pipeGrade': gradeCtrl.text.trim(),
                  'pipeSch': schCtrl.text.trim(),
                  'itemClass': _isClassCategory(cat) ? schCtrl.text.trim() : '',
                  'internalCoating': coat,
                  'quantity': newQty,
                  'lengthMeters': double.tryParse(metersCtrl.text) ?? 0.0,
                  'entity': isReceive ? rLoc : personCtrl.text.trim(),
                  'location': isIssue ? iLoc : '',
                  'jpName': isIssue ? jName : '',
                  'remarks': remarksCtrl.text.trim(),
                  if (isSpoolFab) 'spoolComponents': editSpoolComps,
                  'updatedAt': DateTime.now().toIso8601String(),
                };

                final List<Map<String, String>> diffs = [];
                final keys = [
                  {'k': 'category', 'l': 'Category'},
                  {'k': 'pipeSize', 'l': 'Size'},
                  {'k': 'pipeGrade', 'l': 'Grade'},
                  {'k': 'pipeSch', 'l': 'SCH / Class'},
                  {'k': 'internalCoating', 'l': 'Coating'},
                  {'k': 'quantity', 'l': 'Quantity'},
                  {'k': 'lengthMeters', 'l': 'Meters'},
                  {'k': 'entity', 'l': isReceive ? 'Location' : 'Person'},
                  {'k': 'location', 'l': 'Destination'},
                  {'k': 'jpName', 'l': 'JP Name'},
                  {'k': 'date', 'l': 'Date'},
                  {'k': 'remarks', 'l': 'Remarks'},
                ];

                for (var f in keys) {
                  final k = f['k']!;
                  final l = f['l']!;
                  final ov = (oldTx[k] ?? '').toString().trim();
                  final nv = (newTx[k] ?? '').toString().trim();
                  if (ov != nv) {
                    diffs.add({'field': l, 'old': ov.isEmpty ? '-' : ov, 'new': nv.isEmpty ? '-' : nv});
                  }
                }
                if (isSpoolFab) {
                  final oldCompStr = _formatSpoolComponentsSummary(List.from(oldTx['spoolComponents'] ?? []));
                  final newCompStr = _formatSpoolComponentsSummary(editSpoolComps);
                  if (oldCompStr != newCompStr) {
                    diffs.add({'field': 'Spool Components', 'old': oldCompStr, 'new': newCompStr});
                  }
                }

                setState(() {
                  transactions[index] = newTx;
                  if (diffs.isNotEmpty) {
                    editAuditLogs.insert(0, {
                      'id': const Uuid().v4(),
                      'txId': id,
                      'type': type,
                      'category': cat,
                      'size': sizeCtrl.text.trim(),
                      'grade': gradeCtrl.text.trim(),
                      'editedAt': DateTime.now().toIso8601String(),
                      'changes': diffs,
                      'oldSnapshot': oldTx,
                      'newSnapshot': newTx,
                    });
                  }
                });

                _saveData();
                _syncWithCloud(silent: true);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Updated & Audit Log Created!')));
              },
              child: const Text('Save Changes', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _deleteTransactionById(String id) async {
    if (!await _authenticateAction('Delete Record')) return;
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Move to Recycle Bin?', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        content: const Text('Yeh entry main list se hat kar Settings ke "Recycle Bin" mein chali jayegi. Agar yeh Spool ki entry hai to uske saare components ka stock bhi wapis store mein jud jayega.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              final deletedItem = transactions.firstWhere((item) => item['id'] == id);
              setState(() {
                final trashItem = Map<String, dynamic>.from(deletedItem);
                trashItem['deletedAt'] = DateTime.now().toIso8601String();
                recycleBin.insert(0, trashItem);

                transactions.removeWhere((item) => item['id'] == id);
                if (!deletedTxIds.contains(id)) {
                  deletedTxIds.add(id);
                }
              });
              _saveData();
              _syncWithCloud(silent: true);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Moved to Recycle Bin & Stock Updated!')));
            },
            child: const Text('MOVE TO TRASH', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _restoreFromRecycleBin(Map<String, dynamic> item) async {
    if (!await _authenticateAction('Restore Record')) return;
    final String restoreId = item['id'].toString();

    setState(() {
      recycleBin.removeWhere((x) => x['id'].toString() == restoreId);
      deletedTxIds.removeWhere((id) => id == restoreId);

      final restoredItem = Map<String, dynamic>.from(item);
      restoredItem.remove('deletedAt');
      restoredItem['updatedAt'] = DateTime.now().toIso8601String();

      transactions.removeWhere((t) => t['id'].toString() == restoreId);
      transactions.add(restoredItem);
    });

    await _saveData();

    if (_firebaseUrl.isNotEmpty) {
      try {
        String baseUrl = _firebaseUrl.trim();
        if (!baseUrl.startsWith('http')) baseUrl = 'https://$baseUrl';
        if (baseUrl.endsWith('/')) baseUrl = baseUrl.substring(0, baseUrl.length - 1);
        final syncUri = Uri.parse('$baseUrl/$_cloudStoreId.json');

        await http
            .put(
              syncUri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'updatedAt': DateTime.now().toIso8601String(),
                'transactions': transactions,
                'deletedTxIds': deletedTxIds,
                'deletedLocations': deletedLocations,
                'deletedJpNames': deletedJpNames,
                'deletedCategories': deletedCategories,
                'receivingLocations': receivingLocations,
                'issueLocations': issueLocations,
                'jpNames': jpNames,
                'categories': categories,
                'classCategories': classCategories,
                'meterCategories': meterCategories,
              }),
            )
            .timeout(const Duration(seconds: 8));
      } catch (_) {}
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: Colors.green.shade800,
        content: Text('Restored: ${item['category']} (${item['pipeSize']}) wapis active & stock update ho gaya!'),
      ));
    }
  }

  void _permanentDeleteFromTrash(String id) async {
    if (!await _authenticateAction('Permanent Delete')) return;
    setState(() {
      recycleBin.removeWhere((x) => x['id'] == id);
    });
    _saveData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Permanently removed from Trash!')));
    }
  }

  void _openRecycleBinAndAuditScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              backgroundColor: const Color(0xFF0A2540),
              foregroundColor: Colors.white,
              title: const Text('Recycle Bin & Edit History', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              bottom: const TabBar(
                indicatorColor: Color(0xFFF25F22),
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white60,
                tabs: [
                  Tab(icon: Icon(Icons.delete_sweep), text: 'Recycle Bin'),
                  Tab(icon: Icon(Icons.history_edu), text: 'Edit Audit Log'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                StatefulBuilder(
                  builder: (ctx, setTrashState) => recycleBin.isEmpty
                      ? const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.delete_outline, size: 64, color: Colors.grey),
                              SizedBox(height: 8),
                              Text('Recycle Bin is Empty!', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
                              Text('Deleted records yahan nazar aayenge.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(10),
                          itemCount: recycleBin.length,
                          itemBuilder: (ctx, idx) {
                            final item = recycleBin[idx];
                            final delDate = DateTime.tryParse(item['deletedAt'] ?? '') ?? DateTime.now();
                            final formattedDate = DateFormat('yyyy-MM-dd hh:mm a').format(delDate);
                            final isCut = _isMeterCategory(item['category'] ?? '');
                            final compSummary = (item['spoolComponents'] is List) ? _formatSpoolComponentsSummary(item['spoolComponents'] as List) : '';

                            return Card(
                              elevation: 2,
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Padding(
                                padding: const EdgeInsets.all(12.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(color: Colors.red.shade100, borderRadius: BorderRadius.circular(4)),
                                          child: Text('DELETED: ${item['type']}', style: TextStyle(color: Colors.red.shade900, fontWeight: FontWeight.bold, fontSize: 11)),
                                        ),
                                        Text('Deleted: $formattedDate', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text('${item['category']} - Size: ${item['pipeSize']} | Grade: ${item['pipeGrade']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                    const SizedBox(height: 2),
                                    Text('SCH/Class: ${item['pipeSch'] ?? item['itemClass'] ?? ''} | Coating: ${item['internalCoating']}', style: const TextStyle(fontSize: 12, color: Colors.black87)),
                                    Text('Qty: ${item['quantity']} Pcs ${isCut ? "(${item['lengthMeters']}m)" : ""} | Original Date: ${item['date']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                    if (compSummary.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text('Welded: $compSummary', style: const TextStyle(fontSize: 11, color: Colors.deepOrange, fontWeight: FontWeight.w600)),
                                      ),
                                    if ((item['entity'] ?? '').toString().isNotEmpty || (item['location'] ?? '').toString().isNotEmpty)
                                      Text('Loc/Person: ${item['entity'] ?? item['location']}${(item['jpName'] != null && item['jpName'].toString().isNotEmpty) ? " | JP: ${item['jpName']}" : ""}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                    const Divider(height: 16),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                                          icon: const Icon(Icons.delete_forever, size: 16),
                                          label: const Text('Permanent Delete', style: TextStyle(fontSize: 11)),
                                          onPressed: () {
                                            _permanentDeleteFromTrash(item['id']);
                                            setTrashState(() {});
                                            setState(() {});
                                          },
                                        ),
                                        const SizedBox(width: 8),
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade800),
                                          icon: const Icon(Icons.restore, color: Colors.white, size: 16),
                                          label: const Text('Restore', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                                          onPressed: () async {
                                            await _restoreFromRecycleBin(item);
                                            setTrashState(() {});
                                            setState(() {});
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                editAuditLogs.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.edit_note, size: 64, color: Colors.grey),
                            SizedBox(height: 8),
                            Text('No Edit History Found', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
                            Text('Koi bhi entry edit karne par uski before/after changes yahan dikhengi.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(10),
                        itemCount: editAuditLogs.length,
                        itemBuilder: (ctx, idx) {
                          final log = editAuditLogs[idx];
                          final editTime = DateTime.tryParse(log['editedAt'] ?? '') ?? DateTime.now();
                          final formattedTime = DateFormat('yyyy-MM-dd hh:mm:ss a').format(editTime);
                          final List changes = log['changes'] ?? [];

                          return Card(
                            elevation: 2,
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(12.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(color: Colors.blue.shade100, borderRadius: BorderRadius.circular(4)),
                                        child: Text('${log['type']} UPDATED', style: TextStyle(color: Colors.blue.shade900, fontWeight: FontWeight.bold, fontSize: 11)),
                                      ),
                                      Text(formattedTime, style: const TextStyle(fontSize: 10, color: Colors.grey)),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text('${log['category']} (${log['size']}) - Grade: ${log['grade']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.amber.shade200)),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text('Field Changes (Pehle ➔ Ab Naya):', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0A2540))),
                                        const SizedBox(height: 4),
                                        ...changes.map((ch) => Padding(
                                              padding: const EdgeInsets.symmetric(vertical: 2.0),
                                              child: Row(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text('• ${ch['field']}: ', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                                                  Expanded(
                                                    child: RichText(
                                                      text: TextSpan(
                                                        style: const TextStyle(fontSize: 11, color: Colors.black),
                                                        children: [
                                                          TextSpan(text: '${ch['old']}', style: TextStyle(color: Colors.red.shade700, decoration: TextDecoration.lineThrough)),
                                                          const TextSpan(text: '  ➔  ', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black54)),
                                                          TextSpan(text: '${ch['new']}', style: TextStyle(color: Colors.green.shade800, fontWeight: FontWeight.bold)),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            )),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _renameCategoryDialog(String oldName) {
    final newCtrl = TextEditingController(text: oldName);
    bool cascade = true;
    bool isCls = classCategories.contains(oldName);
    bool isMtr = meterCategories.contains(oldName);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDState) => AlertDialog(
          title: const Text('Edit Category'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: newCtrl, decoration: const InputDecoration(labelText: 'Category Name', border: OutlineInputBorder())),
              const SizedBox(height: 6),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: isCls,
                title: const Text('Class/Rating use karein (SCH ki jagah)?', style: TextStyle(fontSize: 12)),
                onChanged: (v) => setDState(() => isCls = v ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: isMtr,
                title: const Text('Meters (Length) track karein?', style: TextStyle(fontSize: 12)),
                onChanged: (v) => setDState(() => isMtr = v ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: cascade,
                title: const Text('Purani tamam entries mein bhi naya naam update karein?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                onChanged: (v) => setDState(() => cascade = v ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540)),
              onPressed: () {
                final newName = newCtrl.text.trim();
                if (newName.isEmpty) return;

                setState(() {
                  if (newName != oldName) {
                    final idx = categories.indexOf(oldName);
                    if (idx != -1) categories[idx] = newName;
                    final pIdx = pinnedCategories.indexOf(oldName);
                    if (pIdx != -1) pinnedCategories[pIdx] = newName;
                    deletedCategories.remove(newName);
                    if (_formCat == oldName) _formCat = newName;
                  }

                  classCategories.remove(oldName);
                  classCategories.remove(newName);
                  if (isCls) classCategories.add(newName);

                  meterCategories.remove(oldName);
                  meterCategories.remove(newName);
                  if (isMtr) meterCategories.add(newName);

                  if (cascade && newName != oldName) {
                    for (var t in transactions) {
                      if (t['category'] == oldName) {
                        t['category'] = newName;
                        t['updatedAt'] = DateTime.now().toIso8601String();
                      }
                      if (t['spoolComponents'] is List) {
                        for (var c in (t['spoolComponents'] as List)) {
                          if (c is Map && c['category'] == oldName) {
                            c['category'] = newName;
                            t['updatedAt'] = DateTime.now().toIso8601String();
                          }
                        }
                      }
                    }
                  }
                });

                _saveData();
                _syncWithCloud(silent: true);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Category Updated!')));
              },
              child: const Text('Update & Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _deleteCategoryDialog(String name) {
    if (name == 'Spool') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Spool system category hai, isay delete nahi kiya ja sakta.')));
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Category?'),
        content: Text('Kya aap "$name" category ko list se delete karna chahte hain?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              setState(() {
                categories.remove(name);
                pinnedCategories.remove(name);
                classCategories.remove(name);
                meterCategories.remove(name);
                if (!deletedCategories.contains(name)) {
                  deletedCategories.add(name);
                }
                if (_formCat == name && categories.isNotEmpty) {
                  _formCat = categories.first;
                }
              });
              _saveData();
              _syncWithCloud(silent: true);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Category Deleted: $name')));
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _renameLocationOrJpDialog({required bool isLocation, required String oldName}) {
    final newCtrl = TextEditingController(text: oldName);
    bool cascade = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDState) => AlertDialog(
          title: Text('Edit & Rename ${isLocation ? "Location" : "JP Name"}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: newCtrl, decoration: const InputDecoration(labelText: 'New Name', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: cascade,
                title: const Text('Purani tamam entries mein bhi naya naam update karein?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                subtitle: const Text('One-click bulk update across all past records.', style: TextStyle(fontSize: 11, color: Colors.grey)),
                onChanged: (v) => setDState(() => cascade = v ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540)),
              onPressed: () {
                final newName = newCtrl.text.trim();
                if (newName.isEmpty || newName == oldName) {
                  Navigator.pop(ctx);
                  return;
                }
                setState(() {
                  if (isLocation) {
                    final rIdx = receivingLocations.indexOf(oldName);
                    if (rIdx != -1) receivingLocations[rIdx] = newName;
                    final iIdx = issueLocations.indexOf(oldName);
                    if (iIdx != -1) issueLocations[iIdx] = newName;
                    final pIdx = pinnedLocations.indexOf(oldName);
                    if (pIdx != -1) pinnedLocations[pIdx] = newName;
                    deletedLocations.remove(newName);
                  } else {
                    final jIdx = jpNames.indexOf(oldName);
                    if (jIdx != -1) jpNames[jIdx] = newName;
                    final pjIdx = pinnedJpNames.indexOf(oldName);
                    if (pjIdx != -1) pinnedJpNames[pjIdx] = newName;
                    deletedJpNames.remove(newName);
                  }
                  if (cascade) {
                    for (var t in transactions) {
                      if (isLocation) {
                        if (t['entity'] == oldName) {
                          t['entity'] = newName;
                          t['updatedAt'] = DateTime.now().toIso8601String();
                        }
                        if (t['location'] == oldName) {
                          t['location'] = newName;
                          t['updatedAt'] = DateTime.now().toIso8601String();
                        }
                      } else {
                        if (t['jpName'] == oldName) {
                          t['jpName'] = newName;
                          t['updatedAt'] = DateTime.now().toIso8601String();
                        }
                      }
                    }
                  }
                });
                _saveData();
                _syncWithCloud(silent: true);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Renamed & Updated across all records!')));
              },
              child: const Text('Update & Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _deleteLocationOrJp({required bool isLocation, required String name}) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${isLocation ? "Location" : "JP Name"}?'),
        content: Text('Kya aap "$name" ko permanent delete karna chahte hain? Yeh cloud se bhi mit jayega aur dobara wapis nahi aayega.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              setState(() {
                if (isLocation) {
                  receivingLocations.remove(name);
                  issueLocations.remove(name);
                  pinnedLocations.remove(name);
                  if (!deletedLocations.contains(name)) {
                    deletedLocations.add(name);
                  }
                } else {
                  jpNames.remove(name);
                  pinnedJpNames.remove(name);
                  if (!deletedJpNames.contains(name)) {
                    deletedJpNames.add(name);
                  }
                }
              });
              _saveData();
              _syncWithCloud(silent: true);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Permanently Deleted: $name')));
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // Original Company Logo Widget (Asset -> Cached File -> Fallback Monogram)
  Widget _buildCompanyLogoWidget({double height = 32}) {
    Widget fallbackWidget() {
      if (_appDirPath.isNotEmpty) {
        final f = File('$_appDirPath/saari_logo.png');
        if (f.existsSync()) {
          return Image.file(f, height: height, fit: BoxFit.contain);
        }
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('S', style: TextStyle(color: const Color(0xFF103778), fontWeight: FontWeight.w900, fontSize: height * 0.55)),
            Text('A', style: TextStyle(color: const Color(0xFF103778), fontWeight: FontWeight.w900, fontSize: height * 0.55)),
            Text('A', style: TextStyle(color: const Color(0xFFF26522), fontWeight: FontWeight.w900, fontSize: height * 0.55)),
            Text('R', style: TextStyle(color: const Color(0xFF103778), fontWeight: FontWeight.w900, fontSize: height * 0.55)),
            Text('I', style: TextStyle(color: const Color(0xFF103778), fontWeight: FontWeight.w900, fontSize: height * 0.55)),
          ],
        ),
      );
    }

    return Image.asset(
      'assets/logo-updated.png',
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => fallbackWidget(),
    );
  }

  Widget _buildOfficialMonogram() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
          child: _buildCompanyLogoWidget(height: 30),
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('SAARI OIL FIELD SERVICES', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white), overflow: TextOverflow.ellipsis),
              Text('PIPE LINE INVENTORY CONTROL', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: Color(0xFFF25F22), letterSpacing: 0.8)),
            ],
          ),
        ),
      ],
    );
  }

  // Startup Guard / Login Screen
  Widget _buildLoginGuardScreen() {
    void attemptLogin() {
      if (!_isDataLoaded) return;
      if (_loginPinCtrl.text.trim() == _securityPin.trim()) {
        setState(() {
          _isAppUnlocked = true;
          _loginError = '';
          _loginPinCtrl.clear();
        });
      } else {
        setState(() {
          _loginError = 'Galat Password / Master PIN! Dobara koshish karein.';
        });
      }
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0A2540),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 16, offset: Offset(0, 6))],
                    ),
                    child: Column(
                      children: [
                        _buildCompanyLogoWidget(height: 105),
                        const SizedBox(height: 12),
                        const Text(
                          'SAARI OIL FIELD SERVICES',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF0A2540), letterSpacing: 0.6),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'PIPE LINE INVENTORY CONTROL',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFF25F22), letterSpacing: 1.2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  Card(
                    elevation: 6,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: !_isDataLoaded
                          ? const Padding(
                              padding: EdgeInsets.all(20),
                              child: CircularProgressIndicator(),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.security, color: Color(0xFF0A2540)),
                                    SizedBox(width: 8),
                                    Text('AUTHORIZED LOGIN', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF0A2540))),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'App open karne ke liye apna Master PIN darj karein',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                                ),
                                const SizedBox(height: 16),
                                TextField(
                                  controller: _loginPinCtrl,
                                  obscureText: _obscureLoginPin,
                                  keyboardType: TextInputType.number,
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => attemptLogin(),
                                  decoration: InputDecoration(
                                    labelText: 'Password / Master PIN',
                                    prefixIcon: const Icon(Icons.lock_outline),
                                    suffixIcon: IconButton(
                                      icon: Icon(_obscureLoginPin ? Icons.visibility : Icons.visibility_off),
                                      onPressed: () => setState(() => _obscureLoginPin = !_obscureLoginPin),
                                    ),
                                    errorText: _loginError.isNotEmpty ? _loginError : null,
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFF25F22),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 14),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  icon: const Icon(Icons.login),
                                  label: const Text('LOGIN TO APP', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                  onPressed: attemptLogin,
                                ),
                              ],
                            ),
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

  @override
  Widget build(BuildContext context) {
    if (!_isAppUnlocked) {
      return _buildLoginGuardScreen();
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A2540),
        foregroundColor: Colors.white,
        elevation: 2,
        title: _buildOfficialMonogram(),
        actions: [
          IconButton(
            icon: const Icon(Icons.lock_outline, color: Colors.white, size: 22),
            tooltip: 'Lock App',
            onPressed: () {
              setState(() {
                _isAppUnlocked = false;
                _isSettingsUnlocked = false;
                _loginPinCtrl.clear();
                _loginError = '';
              });
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: _isSyncing
                ? const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)))
                : IconButton(icon: const Icon(Icons.cloud_sync, color: Colors.white, size: 24), tooltip: 'Sync', onPressed: () => _syncWithCloud(silent: false)),
          ),
        ],
      ),
      body: _buildCurrentScreen(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _navIndex,
        onDestinationSelected: (i) async {
          if (i == 6 && !_isSettingsUnlocked) {
            if (await _authenticateAction('Open Settings')) {
              setState(() {
                _isSettingsUnlocked = true;
                _navIndex = i;
              });
            }
            return;
          }
          if (i != _navIndex && (i == 1 || i == 2 || i == 3)) {
            _clearFormInputs();
            _resetFormDefaults();
          }
          setState(() => _navIndex = i);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.download), label: 'Receive'),
          NavigationDestination(icon: Icon(Icons.upload), label: 'Issue'),
          NavigationDestination(icon: Icon(Icons.assignment_return), label: 'Return'),
          NavigationDestination(icon: Icon(Icons.inventory_2), label: 'Stock'),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }

  Widget _buildCurrentScreen() {
    if (_navIndex == 0) return _buildDashboard();
    if (_navIndex == 1) return _buildTransactionForm('RECEIVE');
    if (_navIndex == 2) return _buildTransactionForm('ISSUE');
    if (_navIndex == 3) return _buildTransactionForm('RETURN');
    if (_navIndex == 4) return _buildStock();
    if (_navIndex == 5) return _buildHistory();
    return _buildManageAndBackup();
  }

  Widget _buildDashboard() {
    double rec = 0, iss = 0, ret = 0;
    for (var t in transactions) {
      double q = (t['quantity'] as num?)?.toDouble() ?? 0.0;
      if (t['type'] == 'RECEIVE') {
        rec += q;
      } else if (t['type'] == 'RETURN') {
        ret += q;
      } else if (t['type'] == 'ISSUE') {
        if (t['category'] == 'Spool' && t['isSpoolFabricated'] == true && t['spoolComponents'] is List) {
          for (var c in (t['spoolComponents'] as List)) {
            iss += (c['quantity'] as num?)?.toDouble() ?? 0.0;
          }
        } else {
          iss += q;
        }
      }
    }
    double bal = (rec + ret) - iss;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Inventory KPI Summary', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0A2540))),
            Chip(
              avatar: Icon(Icons.cloud, size: 12, color: _lastSyncStatus.startsWith('Synced') ? Colors.green : Colors.blue),
              label: Text(_lastSyncStatus, style: const TextStyle(fontSize: 10)),
              backgroundColor: Colors.blue.shade50,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Card(
          elevation: 2,
          color: const Color(0xFF0A2540),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Available Physical Material in Store', style: TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 4),
                Text('$bal Total Pcs', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: Card(color: Colors.green.shade50, child: Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Total Received', style: TextStyle(fontSize: 11, color: Colors.grey)), Text('$rec Pcs', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontSize: 16))])))),
            Expanded(child: Card(color: Colors.teal.shade50, child: Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Total Returned', style: TextStyle(fontSize: 11, color: Colors.grey)), Text('$ret Pcs', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal, fontSize: 16))])))),
            Expanded(child: Card(color: Colors.orange.shade50, child: Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Total Issued', style: TextStyle(fontSize: 11, color: Colors.grey)), Text('$iss Pcs', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.orange, fontSize: 16))])))),
          ],
        ),
        const SizedBox(height: 14),
        const Text('Recent Activities', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0A2540))),
        ...transactions.reversed.take(6).map((t) {
          IconData icon = t['type'] == 'RECEIVE' ? Icons.arrow_downward : (t['type'] == 'RETURN' ? Icons.assignment_return : Icons.arrow_upward);
          Color color = t['type'] == 'RECEIVE' ? Colors.green : (t['type'] == 'RETURN' ? Colors.teal : Colors.orange);
          final meters = (t['lengthMeters'] ?? 0) > 0 ? " (${t['lengthMeters']}m)" : "";
          final isSpool = (t['category'] == 'Spool' && t['isSpoolFabricated'] == true);
          return Card(
            margin: const EdgeInsets.only(top: 6),
            child: ListTile(
              leading: CircleAvatar(backgroundColor: color.withOpacity(0.12), radius: 20, child: Icon(icon, color: color, size: 20)),
              title: Text('${t['category']} (${t['pipeSize']}) - ${t['internalCoating']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
              subtitle: Text(
                'Grade: ${t['pipeGrade']} | SCH/Class: ${t['pipeSch'] ?? t['itemClass'] ?? ''}\nQty: ${t['quantity']} Pcs$meters | Date: ${t['date']}${isSpool ? '\nComponents: ${(t['spoolComponents'] as List?)?.length ?? 0} welded items' : ''}',
              ),
              trailing: Chip(label: Text(t['type'], style: const TextStyle(color: Colors.white, fontSize: 9)), backgroundColor: color),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildTransactionForm(String type) {
    final isReceive = type == 'RECEIVE';
    final isIssue = type == 'ISSUE';
    final isReturn = type == 'RETURN';

    final sortedCats = _getSortedList(categories, pinnedCategories);
    if (!sortedCats.contains(_formCat) && sortedCats.isNotEmpty) {
      _formCat = sortedCats.first;
    }

    final sortedRecLocs = _getSortedList(receivingLocations, pinnedLocations);
    final sortedIssLocs = _getSortedList(issueLocations, pinnedLocations);
    final sortedJps = _getSortedList(jpNames, pinnedJpNames);

    if (!sortedRecLocs.contains(_formRLoc) && sortedRecLocs.isNotEmpty) _formRLoc = sortedRecLocs.first;
    if (!sortedIssLocs.contains(_formILoc) && sortedIssLocs.isNotEmpty) _formILoc = sortedIssLocs.first;
    if (!sortedJps.contains(_formJp) && sortedJps.isNotEmpty) _formJp = sortedJps.first;

    final isClassCat = _isClassCategory(_formCat);
    final isMeterCat = _isMeterCategory(_formCat);
    final isSpoolIssue = (isIssue && _formCat == 'Spool');

    final curSize = _formSizeCtrl.text.trim();
    final curGrade = _formGradeCtrl.text.trim();
    final curSch = _formSchCtrl.text.trim();

    final totalAvail = (isIssue && !isSpoolIssue) ? _getTotalAvailableToIssue(curSize, curGrade, curSch, _formCat, _formCoat) : 0.0;
    final readyInYard = (isIssue && !isSpoolIssue) ? _getPhysicalStockQty(curSize, curGrade, curSch, _formCat, _formCoat) : 0.0;

    Color themeColor = isReceive ? const Color(0xFF0A2540) : (isReturn ? Colors.teal : const Color(0xFFF25F22));

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Text(
          isReceive ? 'Stock Receiving' : (isReturn ? 'Stock Return (Wapsi)' : 'Stock Issuing'),
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: themeColor),
        ),
        const SizedBox(height: 8),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: themeColor.withOpacity(0.08), borderRadius: BorderRadius.circular(6)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Date: ${DateFormat('yyyy-MM-dd').format(_formDate)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              TextButton.icon(
                icon: const Icon(Icons.calendar_month, size: 16),
                label: const Text('Change'),
                onPressed: () async {
                  final p = await showDatePicker(context: context, initialDate: _formDate, firstDate: DateTime(2000), lastDate: DateTime(2100));
                  if (p != null) setState(() => _formDate = p);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        DropdownButtonFormField<String>(
          value: _formCat,
          items: sortedCats.map((c) {
            final isPin = pinnedCategories.contains(c);
            return DropdownMenuItem(
              value: c,
              child: Row(
                children: [
                  if (isPin) const Icon(Icons.star, size: 14, color: Colors.amber),
                  if (isPin) const SizedBox(width: 4),
                  Text(c, style: TextStyle(fontSize: 13, fontWeight: isPin ? FontWeight.bold : FontWeight.normal)),
                ],
              ),
            );
          }).toList(),
          onChanged: (v) {
            setState(() {
              _formCat = v!;
              if (_formCat == 'Spool' && isIssue && _formQtyCtrl.text.trim().isEmpty) {
                _formQtyCtrl.text = '1';
              }
            });
          },
          decoration: const InputDecoration(labelText: 'Item Category (⭐ Starred is Default) *'),
        ),
        const SizedBox(height: 8),

        if (isSpoolIssue)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFF25F22)),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: Color(0xFFF25F22), size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Spool Issue Mode: Pehle se Spool stock hona zaroori nahi. Neeche components (Cut Piece, Elbow, Reducer waghera) add karein — wo automatically Stock se minus honge.',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF0A2540)),
                  ),
                ),
              ],
            ),
          ),

        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _formSizeCtrl,
                decoration: InputDecoration(labelText: isSpoolIssue ? 'Spool Size / Tag *' : 'Size *'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _formGradeCtrl,
                decoration: const InputDecoration(labelText: 'Grade *'),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        TextField(
          controller: _formSchCtrl,
          decoration: InputDecoration(labelText: isClassCat ? 'Class / Rating (Strict) *' : 'Pipe SCH (Strict) *'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),

        DropdownButtonFormField<String>(
          value: _formCoat,
          items: coatingOptions.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13)))).toList(),
          onChanged: (v) => setState(() => _formCoat = v!),
          decoration: const InputDecoration(labelText: 'Coating *'),
        ),
        const SizedBox(height: 8),

        if (isIssue && !isSpoolIssue) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: totalAvail > 0 ? Colors.green.shade50 : Colors.red.shade50, borderRadius: BorderRadius.circular(6)),
            child: Text(
              'Available: $totalAvail Pcs (Yard Ready: $readyInYard)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: totalAvail > 0 ? Colors.green.shade800 : Colors.red.shade800),
            ),
          ),
          const SizedBox(height: 8),
        ],

        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _formQtyCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: isSpoolIssue ? 'Spool Quantity (Pcs) *' : 'Quantity (Pieces) *'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (isMeterCat) ...[
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _formMetersCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Kul Length (Meters) *'),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),

        // SPOOL WELDED COMPONENTS BUILDER
        if (isSpoolIssue) ...[
          Card(
            elevation: 2,
            color: const Color(0xFFFFF7ED),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: const BorderSide(color: Color(0xFFF25F22))),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Spool Components (Cut Piece / Elbow / Reducer)',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0A2540)),
                        ),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0A2540),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        icon: const Icon(Icons.add, color: Colors.white, size: 16),
                        label: const Text('Add Item', style: TextStyle(color: Colors.white, fontSize: 12)),
                        onPressed: () async {
                          final comp = await _showAddSpoolComponentDialog(currentComponents: _spoolComponents);
                          if (comp != null) {
                            setState(() => _spoolComponents.add(comp));
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_spoolComponents.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Abhi koi component add nahi hua. Upar "Add Item" dabaa kar Cut Piece, Elbow, Reducer waghera add karein.',
                        style: TextStyle(fontSize: 12, color: Colors.redAccent),
                      ),
                    )
                  else
                    ...List.generate(_spoolComponents.length, (idx) {
                      final c = _spoolComponents[idx];
                      final isM = _isMeterCategory(c['category'] ?? '');
                      final mText = isM ? ' (${c['lengthMeters']} m)' : '';
                      return Container(
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.black12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${c['category']} — Size: ${c['pipeSize']} | Grade: ${c['pipeGrade']}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                  Text(
                                    '${_isClassCategory(c['category']) ? 'Class' : 'SCH'}: ${c['pipeSch']} | ${c['internalCoating']} | Qty: ${c['quantity']} Pcs$mText',
                                    style: const TextStyle(fontSize: 11, color: Colors.black87),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                              onPressed: () => setState(() => _spoolComponents.removeAt(idx)),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],

        if (isReceive)
          DropdownButtonFormField<String>(
            value: sortedRecLocs.contains(_formRLoc) ? _formRLoc : (sortedRecLocs.isNotEmpty ? sortedRecLocs.first : null),
            items: sortedRecLocs.map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
            onChanged: (v) => setState(() => _formRLoc = v!),
            decoration: const InputDecoration(labelText: 'Receiving Location *'),
          ),

        if (isIssue) ...[
          TextField(controller: _formPersonCtrl, decoration: const InputDecoration(labelText: 'Issued To / Person *')),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: sortedIssLocs.contains(_formILoc) ? _formILoc : (sortedIssLocs.isNotEmpty ? sortedIssLocs.first : null),
            items: sortedIssLocs.map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
            onChanged: (v) => setState(() => _formILoc = v!),
            decoration: const InputDecoration(labelText: 'Destination Location / Line *'),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: sortedJps.contains(_formJp) ? _formJp : (sortedJps.isNotEmpty ? sortedJps.first : null),
            items: sortedJps.map((j) => DropdownMenuItem(value: j, child: Text(j))).toList(),
            onChanged: (v) => setState(() => _formJp = v!),
            decoration: const InputDecoration(labelText: 'JP Name *'),
          ),
        ],

        if (isReturn)
          TextField(controller: _formPersonCtrl, decoration: const InputDecoration(labelText: 'Returned From (Site / Person) *')),

        const SizedBox(height: 8),
        TextField(controller: _formRemarksCtrl, decoration: const InputDecoration(labelText: 'Remarks')),
        const SizedBox(height: 16),

        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: themeColor, padding: const EdgeInsets.symmetric(vertical: 14)),
          onPressed: () async {
            final s = _formSizeCtrl.text.trim();
            final g = _formGradeCtrl.text.trim();
            final sch = _formSchCtrl.text.trim();
            double req = double.tryParse(_formQtyCtrl.text) ?? 0;
            double reqM = double.tryParse(_formMetersCtrl.text) ?? 0.0;

            if (s.isEmpty || g.isEmpty || req <= 0) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill mandatory fields!')));
              return;
            }
            if (isMeterCat && reqM <= 0) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Length (Meters) daalna zaroori hai!')));
              return;
            }

            if (isIssue && !isSpoolIssue) {
              final fresh = _getTotalAvailableToIssue(s, g, sch, _formCat, _formCoat);
              if (req > fresh) {
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Insufficient Stock', style: TextStyle(color: Colors.red)),
                    content: Text('Available only: $fresh Pcs'),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
                  ),
                );
                return;
              }
            } else if (isSpoolIssue) {
              if (_spoolComponents.isEmpty) {
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Components Zaroori Hain', style: TextStyle(color: Colors.red)),
                    content: const Text('Spool issue karne se pehle kam az kam 1 component (Cut Piece, Elbow, Reducer waghera) add karein.'),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
                  ),
                );
                return;
              }

              // Check aggregate stock of all Spool components
              final Map<String, double> reqMap = {};
              final Map<String, Map<String, dynamic>> sampleMap = {};
              for (var c in _spoolComponents) {
                final k = '${c['category']}|${_norm(c['pipeSize'])}|${_norm(c['pipeGrade'])}|${_norm(c['pipeSch'])}|${_norm(c['internalCoating'])}';
                reqMap[k] = (reqMap[k] ?? 0.0) + ((c['quantity'] as num?)?.toDouble() ?? 0.0);
                sampleMap[k] = c;
              }
              for (var entry in reqMap.entries) {
                final c = sampleMap[entry.key]!;
                final avail = _getTotalAvailableToIssue(
                  c['pipeSize'] ?? '',
                  c['pipeGrade'] ?? '',
                  c['pipeSch'] ?? '',
                  c['category'] ?? '',
                  c['internalCoating'] ?? '',
                );
                if (entry.value > avail) {
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Insufficient Component Stock', style: TextStyle(color: Colors.red)),
                      content: Text('${c['category']} (${c['pipeSize']} | ${c['pipeGrade']}): Required ${entry.value} Pcs, Available sirf $avail Pcs hain!'),
                      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
                    ),
                  );
                  return;
                }
              }
            }

            if (!await _authenticateAction('$type Material')) return;

            final nowIso = DateTime.now().toIso8601String();
            setState(() {
              transactions.add({
                'id': const Uuid().v4(),
                'type': type,
                'category': _formCat,
                if (isSpoolIssue) 'isSpoolFabricated': true,
                if (isSpoolIssue) 'spoolComponents': _spoolComponents.map((e) => Map<String, dynamic>.from(e)).toList(),
                'pipeSize': s,
                'pipeGrade': g,
                'pipeSch': sch,
                'itemClass': isClassCat ? sch : '',
                'internalCoating': _formCoat,
                'quantity': req,
                'lengthMeters': isMeterCat ? reqM : 0.0,
                'entity': isReceive ? _formRLoc : _formPersonCtrl.text.trim(),
                'location': isIssue ? _formILoc : '',
                'jpName': isIssue ? _formJp : '',
                'date': DateFormat('yyyy-MM-dd').format(_formDate),
                'remarks': _formRemarksCtrl.text.trim(),
                'createdAt': nowIso,
                'updatedAt': nowIso,
              });
            });

            final savedCat = _formCat;
            _clearFormInputs();
            _resetFormDefaults();
            _saveData();
            _syncWithCloud(silent: true);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved: $savedCat $type successfully!')));
              setState(() => _navIndex = 0);
            }
          },
          child: Text('AUTHORIZE & SUBMIT $type', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _buildStock() {
    final allSpecMap = _getNormalizedSpecMap();
    final normQuery = _norm(_stockSearchQuery);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search, size: 18),
                    hintText: 'Search Grade, Class, Size, SCH...',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                  ),
                  onChanged: (v) => setState(() => _stockSearchQuery = v.trim().toLowerCase()),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540)),
                icon: const Icon(Icons.file_download, color: Colors.white, size: 16),
                label: const Text('Export', style: TextStyle(color: Colors.white)),
                onPressed: () => _showExportChoiceDialog('STOCK'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: categories.map((cat) {
              final isPainted = (cat == 'Painting Pipe' || cat == 'Painting Bend');
              final isMeter = _isMeterCategory(cat);
              final isClass = _isClassCategory(cat);

              final relevant = allSpecMap.values.where((spec) {
                final s = spec['size']!;
                final g = spec['grade']!;
                final sch = spec['sch']!;
                if (_stockSearchQuery.isNotEmpty) {
                  final matchesRaw = s.toLowerCase().contains(_stockSearchQuery) ||
                      g.toLowerCase().contains(_stockSearchQuery) ||
                      sch.toLowerCase().contains(_stockSearchQuery) ||
                      cat.toLowerCase().contains(_stockSearchQuery);
                  final matchesNorm = normQuery.isNotEmpty &&
                      (_norm(s).contains(normQuery) || _norm(g).contains(normQuery) || _norm(sch).contains(normQuery));
                  if (!matchesRaw && !matchesNorm) return false;
                }
                double c = _getPhysicalStockQty(s, g, sch, cat, 'Internal Coated');
                double u = _getPhysicalStockQty(s, g, sch, cat, 'Without Internal Coating');
                return (c > 0 || u > 0);
              }).toList();

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ExpansionTile(
                  initiallyExpanded: relevant.isNotEmpty,
                  title: Row(
                    children: [
                      Text(cat, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0A2540))),
                      if (isPainted) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: BorderRadius.circular(4), border: Border.all(color: Colors.teal)),
                          child: const Text('Ready in Yard', style: TextStyle(fontSize: 9, color: Colors.teal, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ],
                  ),
                  children: relevant.isEmpty
                      ? [
                          Padding(
                            padding: const EdgeInsets.all(12.0),
                            child: Text(
                              cat == 'Spool'
                                  ? 'Spool store mein components weld kar ke direct issue hota hai.'
                                  : 'No stock recorded.',
                              style: const TextStyle(color: Colors.grey, fontSize: 12),
                            ),
                          ),
                        ]
                      : relevant.map((spec) {
                          final s = spec['size']!;
                          final g = spec['grade']!;
                          final sch = spec['sch']!;
                          double c = _getPhysicalStockQty(s, g, sch, cat, 'Internal Coated');
                          double u = _getPhysicalStockQty(s, g, sch, cat, 'Without Internal Coating');
                          double cm = _getPhysicalStockMeters(s, g, sch, cat, 'Internal Coated');
                          double um = _getPhysicalStockMeters(s, g, sch, cat, 'Without Internal Coating');

                          return Container(
                            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.black12)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                  Expanded(
                                    child: Text(
                                      'Size: $s | Grade: $g | ${isClass ? "Class" : "SCH"}: $sch',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                    ),
                                  ),
                                  Text('Total: ${c + u} Pcs', style: TextStyle(fontWeight: FontWeight.bold, color: isPainted ? Colors.teal : Colors.blueAccent)),
                                ]),
                                if (isMeter) Text('Length: ${cm + um} Meters', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                                const Divider(height: 10),
                                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                  const Text('Internal Coated:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                  Text('$c Pcs${isMeter ? " ($cm m)" : ""}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: c > 0 ? Colors.green.shade800 : Colors.grey)),
                                ]),
                                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                  const Text('Without Coating:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                  Text('$u Pcs${isMeter ? " ($um m)" : ""}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: u > 0 ? Colors.green.shade800 : Colors.grey)),
                                ]),
                              ],
                            ),
                          );
                        }).toList(),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildHistory() {
    // Newest entry at the TOP (Reverse order: Last entry first, older ones below)
    final filtered = transactions.reversed.where((t) {
      if (_historyTypeFilter == 'RECEIVE' && t['type'] != 'RECEIVE') return false;
      if (_historyTypeFilter == 'ISSUE' && t['type'] != 'ISSUE') return false;
      if (_historyTypeFilter == 'RETURN' && t['type'] != 'RETURN') return false;

      if (_historyCoatingFilter != 'ALL') {
        if ((t['internalCoating'] ?? '') != _historyCoatingFilter) return false;
      }

      if (_historyStartDate != null && _historyEndDate != null) {
        final tDate = DateTime.tryParse(t['date'] ?? '');
        if (tDate != null) {
          final entryDay = DateTime(tDate.year, tDate.month, tDate.day);
          final startDay = DateTime(_historyStartDate!.year, _historyStartDate!.month, _historyStartDate!.day);
          final endDay = DateTime(_historyEndDate!.year, _historyEndDate!.month, _historyEndDate!.day);
          if (entryDay.isBefore(startDay) || entryDay.isAfter(endDay)) return false;
        }
      }

      if (_historySearchQuery.isNotEmpty) {
        final q = _historySearchQuery;
        final loc = (t['entity'] ?? t['location'] ?? '').toString().toLowerCase();
        final jp = (t['jpName'] ?? '').toString().toLowerCase();
        final g = (t['pipeGrade'] ?? '').toString().toLowerCase();
        final s = (t['pipeSize'] ?? '').toString().toLowerCase();
        final sch = (t['pipeSch'] ?? t['itemClass'] ?? '').toString().toLowerCase();
        final cat = (t['category'] ?? '').toString().toLowerCase();
        final dt = (t['date'] ?? '').toString().toLowerCase();
        final coat = (t['internalCoating'] ?? '').toString().toLowerCase();
        final compStr = (t['spoolComponents'] is List) ? _formatSpoolComponentsSummary(t['spoolComponents'] as List).toLowerCase() : '';
        return loc.contains(q) || jp.contains(q) || g.contains(q) || s.contains(q) || sch.contains(q) || cat.contains(q) || dt.contains(q) || coat.contains(q) || compStr.contains(q);
      }
      return true;
    }).toList();

    final Map<String, double> summaryTotals = {};
    final Map<String, double> summaryMeters = {};
    for (var t in filtered) {
      final c = t['category'] ?? 'Other';
      final q = (t['quantity'] as num?)?.toDouble() ?? 0.0;
      summaryTotals[c] = (summaryTotals[c] ?? 0.0) + q;
      if (_isMeterCategory(c)) {
        summaryMeters[c] = (summaryMeters[c] ?? 0.0) + ((t['lengthMeters'] as num?)?.toDouble() ?? 0.0);
      }
    }

    if (_selectedSummaryCategory != null && !summaryTotals.containsKey(_selectedSummaryCategory)) {
      _selectedSummaryCategory = null;
    }

    String dateRangeLabel = (_historyStartDate != null && _historyEndDate != null)
        ? '${DateFormat('dd/MM/yy').format(_historyStartDate!)} - ${DateFormat('dd/MM/yy').format(_historyEndDate!)}'
        : 'Date Range';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search, size: 18),
                    hintText: 'Search Grade, Class, Coating, JP...',
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                    suffixIcon: _historySearchQuery.isNotEmpty
                        ? IconButton(icon: const Icon(Icons.clear, size: 16), onPressed: () => setState(() => _historySearchQuery = ''))
                        : null,
                  ),
                  onChanged: (v) => setState(() => _historySearchQuery = v.trim().toLowerCase()),
                ),
              ),
              const SizedBox(width: 6),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: (_historyStartDate != null) ? Colors.teal : const Color(0xFF0A2540),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                ),
                icon: const Icon(Icons.date_range, color: Colors.white, size: 16),
                label: Text(dateRangeLabel, style: const TextStyle(color: Colors.white, fontSize: 11)),
                onPressed: () async {
                  final range = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    initialDateRange: (_historyStartDate != null && _historyEndDate != null)
                        ? DateTimeRange(start: _historyStartDate!, end: _historyEndDate!)
                        : null,
                  );
                  if (range != null) {
                    setState(() {
                      _historyStartDate = range.start;
                      _historyEndDate = range.end;
                    });
                  }
                },
              ),
              if (_historyStartDate != null)
                IconButton(
                  icon: const Icon(Icons.cancel, color: Colors.red, size: 20),
                  tooltip: 'Clear Date Filter',
                  onPressed: () => setState(() {
                    _historyStartDate = null;
                    _historyEndDate = null;
                  }),
                ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(label: const Text('All Types'), selected: _historyTypeFilter == 'ALL', onSelected: (_) => setState(() => _historyTypeFilter = 'ALL')),
                const SizedBox(width: 4),
                FilterChip(label: const Text('Receiving'), selected: _historyTypeFilter == 'RECEIVE', onSelected: (_) => setState(() => _historyTypeFilter = 'RECEIVE')),
                const SizedBox(width: 4),
                FilterChip(label: const Text('Issuing'), selected: _historyTypeFilter == 'ISSUE', onSelected: (_) => setState(() => _historyTypeFilter = 'ISSUE')),
                const SizedBox(width: 4),
                FilterChip(label: const Text('Returns'), selected: _historyTypeFilter == 'RETURN', onSelected: (_) => setState(() => _historyTypeFilter = 'RETURN')),
              ],
            ),
          ),
        ),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const Text('Coating: ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0A2540))),
                FilterChip(
                  label: const Text('All Coatings', style: TextStyle(fontSize: 11)),
                  selected: _historyCoatingFilter == 'ALL',
                  onSelected: (_) => setState(() => _historyCoatingFilter = 'ALL'),
                ),
                const SizedBox(width: 4),
                FilterChip(
                  label: const Text('Internal Coated', style: TextStyle(fontSize: 11)),
                  selected: _historyCoatingFilter == 'Internal Coated',
                  selectedColor: Colors.blue.shade100,
                  onSelected: (_) => setState(() => _historyCoatingFilter = 'Internal Coated'),
                ),
                const SizedBox(width: 4),
                FilterChip(
                  label: const Text('Without Internal Coating', style: TextStyle(fontSize: 11)),
                  selected: _historyCoatingFilter == 'Without Internal Coating',
                  selectedColor: Colors.amber.shade100,
                  onSelected: (_) => setState(() => _historyCoatingFilter = 'Without Internal Coating'),
                ),
              ],
            ),
          ),
        ),

        if (summaryTotals.isNotEmpty)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Colors.blueGrey.shade50, borderRadius: BorderRadius.circular(6)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Expanded(
                    child: Text(
                      'Filtered Summary (${filtered.length} entries) — Tap category to highlight:',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2)),
                    icon: const Icon(Icons.file_download, color: Colors.white, size: 12),
                    label: const Text('Export Excel/PDF', style: TextStyle(color: Colors.white, fontSize: 10)),
                    onPressed: () => _showExportChoiceDialog(_historyTypeFilter, customList: filtered),
                  ),
                ]),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: summaryTotals.entries.map((e) {
                    final mTotal = summaryMeters[e.key] ?? 0.0;
                    final mTxt = (_isMeterCategory(e.key) && mTotal > 0) ? ' (${mTotal.toStringAsFixed(1)} m)' : '';
                    final isSelected = (_selectedSummaryCategory == e.key);
                    return FilterChip(
                      visualDensity: VisualDensity.compact,
                      selected: isSelected,
                      selectedColor: const Color(0xFFF25F22),
                      checkmarkColor: Colors.white,
                      backgroundColor: Colors.white,
                      side: BorderSide(color: isSelected ? const Color(0xFFF25F22) : Colors.black26),
                      label: Text(
                        '${e.key}: ${e.value.toStringAsFixed(0)} Pcs$mTxt',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: isSelected ? Colors.white : const Color(0xFF0A2540),
                        ),
                      ),
                      onSelected: (_) {
                        setState(() {
                          _selectedSummaryCategory = isSelected ? null : e.key;
                        });
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('No records found for this filter.'))
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final t = filtered[index];
                    final tId = t['id'];
                    final isCategoryHighlighted = (_selectedSummaryCategory != null && t['category'] == _selectedSummaryCategory);
                    final isTouched = (_highlightedTxId == tId);
                    final isHighlighted = isCategoryHighlighted || isTouched;

                    IconData icon = t['type'] == 'RECEIVE' ? Icons.arrow_downward : (t['type'] == 'RETURN' ? Icons.assignment_return : Icons.arrow_upward);
                    Color color = t['type'] == 'RECEIVE' ? Colors.green : (t['type'] == 'RETURN' ? Colors.teal : Colors.orange);
                    final meters = (t['lengthMeters'] ?? 0) > 0 ? " (${t['lengthMeters']}m)" : "";
                    final List comps = (t['spoolComponents'] is List) ? (t['spoolComponents'] as List) : [];

                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      color: isCategoryHighlighted
                          ? const Color(0xFFFEF08A)
                          : (isTouched ? const Color(0xFFFEF3C7) : Colors.white),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(
                          color: isHighlighted ? const Color(0xFFF25F22) : Colors.black12,
                          width: isHighlighted ? 2.4 : 1,
                        ),
                      ),
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _highlightedTxId = (isTouched ? null : tId);
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            children: [
                              ListTile(
                                leading: CircleAvatar(backgroundColor: color.withOpacity(0.12), radius: 18, child: Icon(icon, color: color, size: 16)),
                                title: Row(
                                  children: [
                                    Expanded(child: Text('${t['category']} (${t['pipeSize']}) - ${t['internalCoating']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                                    if (isCategoryHighlighted)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(color: const Color(0xFFF25F22), borderRadius: BorderRadius.circular(4)),
                                        child: const Text('SELECTED', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                                      )
                                    else if (isTouched)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(color: const Color(0xFF0A2540), borderRadius: BorderRadius.circular(4)),
                                        child: const Text('TOUCHED', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                                      ),
                                  ],
                                ),
                                subtitle: Text(
                                  'Grade: ${t['pipeGrade']} | SCH/Class: ${t['pipeSch'] ?? t['itemClass'] ?? ''}\nQty: ${t['quantity']} Pcs$meters | Date: ${t['date']}\nLoc: ${t['entity'] ?? t['location']}${(t['jpName'] != null && t['jpName'].toString().isNotEmpty) ? ' | JP: ${t['jpName']}' : ''}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(icon: const Icon(Icons.edit, color: Colors.blue, size: 18), onPressed: () => _editTransactionById(tId)),
                                    IconButton(icon: const Icon(Icons.delete, color: Colors.red, size: 18), onPressed: () => _deleteTransactionById(tId)),
                                  ],
                                ),
                              ),
                              if (comps.isNotEmpty)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.orange.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: Colors.orange.shade200),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('Spool Welded Components (Minus from Stock):', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF0A2540))),
                                      const SizedBox(height: 2),
                                      ...comps.map((c) {
                                        final cm = (c['lengthMeters'] ?? 0) > 0 ? ' (${c['lengthMeters']}m)' : '';
                                        return Text(
                                          '• ${c['category']}: ${c['pipeSize']} | ${c['pipeGrade']} | ${c['pipeSch']} — ${c['quantity']} Pcs$cm',
                                          style: const TextStyle(fontSize: 10.5, color: Colors.black87),
                                        );
                                      }),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // Settings Screen
  Widget _buildManageAndBackup() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Settings & Database', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0A2540))),
          IconButton(
            icon: const Icon(Icons.lock, color: Colors.red),
            tooltip: 'Lock',
            onPressed: () {
              setState(() {
                _isSettingsUnlocked = false;
                _navIndex = 0;
              });
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Settings Locked!')));
            },
          ),
        ]),
        const SizedBox(height: 6),

        Card(
          color: const Color(0xFFFFF7ED),
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: const BorderSide(color: Color(0xFFF25F22), width: 1.2)),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Color(0xFFF25F22),
              child: Icon(Icons.restore_from_trash, color: Colors.white, size: 24),
            ),
            title: const Text('Recycle Bin & Edit History', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0A2540))),
            subtitle: Text('Deleted items: ${recycleBin.length} | Edit Audit logs: ${editAuditLogs.length}', style: const TextStyle(fontSize: 11, color: Colors.black87)),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Color(0xFFF25F22)),
            onTap: _openRecycleBinAndAuditScreen,
          ),
        ),
        const SizedBox(height: 10),

        // Category Default Priority
        Card(
          color: Colors.amber.shade50,
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Icon(Icons.star, color: Colors.amber, size: 20),
                  SizedBox(width: 6),
                  Expanded(child: Text('Category Default Priority (Star ⭐ to Set Default)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                ]),
                const SizedBox(height: 4),
                const Text('Jis category par tap karenge wo Receive/Issue form mein pehle se auto-select hogi:', style: TextStyle(fontSize: 11)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: categories.map((c) {
                    final isPin = pinnedCategories.contains(c);
                    return FilterChip(
                      avatar: Icon(isPin ? Icons.star : Icons.star_border, size: 14, color: isPin ? Colors.amber.shade900 : Colors.grey),
                      label: Text(c, style: TextStyle(fontSize: 11, fontWeight: isPin ? FontWeight.bold : FontWeight.normal)),
                      selected: isPin,
                      onSelected: (val) {
                        setState(() {
                          if (val) {
                            pinnedCategories.insert(0, c);
                          } else {
                            pinnedCategories.remove(c);
                          }
                        });
                        _saveData();
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 20),

        // Manage Categories (Add / Edit & Rename / Delete)
        const Text('Manage Categories (e.g. Black Pipe) — Tap to Edit | 🗑️ Delete', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _catInputCtrl,
              decoration: const InputDecoration(
                labelText: 'New Category (e.g. Black Pipe)',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 0),
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(Icons.add_circle, color: Color(0xFF0A2540), size: 30),
            onPressed: () {
              final newCat = _catInputCtrl.text.trim();
              if (newCat.isEmpty) return;
              if (categories.any((c) => c.toLowerCase() == newCat.toLowerCase())) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Yeh category pehle se maujood hai!')));
                return;
              }
              setState(() {
                categories.add(newCat);
                deletedCategories.remove(newCat);
                if (_newCatIsClass && !classCategories.contains(newCat)) classCategories.add(newCat);
                if (_newCatIsMeter && !meterCategories.contains(newCat)) meterCategories.add(newCat);
                _newCatIsClass = false;
                _newCatIsMeter = false;
              });
              _saveData();
              _syncWithCloud(silent: true);
              _catInputCtrl.clear();
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('New Category Added: $newCat')));
            },
          ),
        ]),
        Row(
          children: [
            Expanded(
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _newCatIsClass,
                title: const Text('Uses Class?', style: TextStyle(fontSize: 11)),
                onChanged: (v) => setState(() => _newCatIsClass = v ?? false),
              ),
            ),
            Expanded(
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _newCatIsMeter,
                title: const Text('Track Meters?', style: TextStyle(fontSize: 11)),
                onChanged: (v) => setState(() => _newCatIsMeter = v ?? false),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          children: categories.map((c) {
            return Chip(
              label: InkWell(
                onTap: () => _renameCategoryDialog(c),
                child: Text(c, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
              ),
              deleteIcon: c == 'Spool' ? const Icon(Icons.lock_outline, size: 14, color: Colors.grey) : const Icon(Icons.delete_outline, size: 16, color: Colors.red),
              onDeleted: () => _deleteCategoryDialog(c),
            );
          }).toList(),
        ),
        const Divider(height: 20),

        Card(
          color: Colors.blue.shade50,
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Text('Firebase Cloud Sync', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  Text(_lastSyncStatus, style: TextStyle(fontSize: 10, color: _lastSyncStatus.startsWith('Synced') ? Colors.green.shade800 : Colors.blue)),
                ]),
                const SizedBox(height: 6),
                TextField(controller: _firebaseUrlCtrl, decoration: const InputDecoration(labelText: 'Firebase URL', border: OutlineInputBorder(), hintText: 'https://...firebaseio.com')),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: TextField(controller: _cloudIdCtrl, decoration: const InputDecoration(labelText: 'Branch Key', border: OutlineInputBorder()))),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540)),
                    onPressed: () {
                      setState(() {
                        _firebaseUrl = _firebaseUrlCtrl.text.trim();
                        _cloudStoreId = _cloudIdCtrl.text.trim();
                      });
                      _saveData();
                      _syncWithCloud(silent: false);
                    },
                    child: const Text('Connect', style: TextStyle(color: Colors.white)),
                  ),
                ]),
              ],
            ),
          ),
        ),
        const Divider(height: 20),

        Card(
          color: Colors.amber.shade50,
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Master PIN Security', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                Text('Current: $_securityPin', style: const TextStyle(fontSize: 11)),
              ]),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540)),
                onPressed: () {
                  final oCtrl = TextEditingController();
                  final nCtrl = TextEditingController();
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Change PIN'),
                      content: Column(mainAxisSize: MainAxisSize.min, children: [
                        TextField(controller: oCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Current PIN')),
                        TextField(controller: nCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'New PIN')),
                      ]),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                        ElevatedButton(
                          onPressed: () {
                            if (oCtrl.text.trim() == _securityPin.trim() && nCtrl.text.trim().isNotEmpty) {
                              setState(() => _securityPin = nCtrl.text.trim());
                              _saveData();
                              Navigator.pop(ctx);
                            }
                          },
                          child: const Text('Save'),
                        ),
                      ],
                    ),
                  );
                },
                child: const Text('Change', style: TextStyle(color: Colors.white)),
              ),
            ]),
          ),
        ),
        const Divider(height: 20),

        const Text('Backup & Data Protection', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Card(
          color: Colors.green.shade50,
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Daily Auto-Backup Active', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontSize: 12)),
                const SizedBox(height: 6),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A2540)),
                  icon: const Icon(Icons.download, color: Colors.white, size: 14),
                  label: const Text('Export Backup File', style: TextStyle(color: Colors.white)),
                  onPressed: () async {
                    final dir = await getApplicationDocumentsDirectory();
                    final bFile = File('${dir.path}/SOFS_Backup_${DateTime.now().millisecondsSinceEpoch}.json');
                    final str = jsonEncode({
                      'timestamp': DateTime.now().toIso8601String(),
                      'transactions': transactions,
                      'deletedTxIds': deletedTxIds,
                      'recycleBin': recycleBin,
                      'editAuditLogs': editAuditLogs,
                      'deletedLocations': deletedLocations,
                      'deletedJpNames': deletedJpNames,
                      'deletedCategories': deletedCategories,
                      'receivingLocations': receivingLocations,
                      'issueLocations': issueLocations,
                      'jpNames': jpNames,
                      'categories': categories,
                      'classCategories': classCategories,
                      'meterCategories': meterCategories,
                      'securityPin': _securityPin,
                    });
                    await bFile.writeAsString(str);
                    Clipboard.setData(ClipboardData(text: str));
                    if (mounted) {
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Backup Saved!'),
                          content: Text('File:\n${bFile.path}\n\nClipboard mein bhi copy ho gaya hai.'),
                          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
                        ),
                      );
                    }
                  },
                ),
                const SizedBox(height: 8),
                TextField(controller: _restoreTextCtrl, maxLines: 2, decoration: const InputDecoration(hintText: 'Paste backup JSON to restore...', border: OutlineInputBorder())),
                const SizedBox(height: 6),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade800),
                  onPressed: () async {
                    if (_restoreTextCtrl.text.isEmpty || !await _authenticateAction('Restore')) return;
                    try {
                      final data = jsonDecode(_restoreTextCtrl.text.trim());
                      setState(() {
                        if (data['transactions'] != null) transactions = List<Map<String, dynamic>>.from(data['transactions']);
                        if (data['deletedTxIds'] != null) deletedTxIds = List<String>.from(data['deletedTxIds']);
                        if (data['recycleBin'] != null) recycleBin = List<Map<String, dynamic>>.from(data['recycleBin']);
                        if (data['editAuditLogs'] != null) editAuditLogs = List<Map<String, dynamic>>.from(data['editAuditLogs']);
                        if (data['deletedLocations'] != null) deletedLocations = List<String>.from(data['deletedLocations']);
                        if (data['deletedJpNames'] != null) deletedJpNames = List<String>.from(data['deletedJpNames']);
                        if (data['deletedCategories'] != null) deletedCategories = List<String>.from(data['deletedCategories']);
                        if (data['receivingLocations'] != null) receivingLocations = List<String>.from(data['receivingLocations']);
                        if (data['issueLocations'] != null) issueLocations = List<String>.from(data['issueLocations']);
                        if (data['jpNames'] != null) jpNames = List<String>.from(data['jpNames']);
                        if (data['categories'] != null) categories = List<String>.from(data['categories']);
                        if (data['classCategories'] != null) classCategories = List<String>.from(data['classCategories']);
                        if (data['meterCategories'] != null) meterCategories = List<String>.from(data['meterCategories']);
                      });
                      _saveData();
                      _syncWithCloud(silent: true);
                      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Restored Successfully!')));
                    } catch (_) {}
                  },
                  child: const Text('Restore from Text', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 20),

        const Text('Receiving Locations (Tap to Edit/Rename | 🗑️ to Delete)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: TextField(controller: _rLocInputCtrl, decoration: const InputDecoration(labelText: 'New Receiving Location', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 0)))),
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(Icons.add_circle, color: Colors.blue, size: 28),
            onPressed: () {
              if (_rLocInputCtrl.text.isNotEmpty) {
                final newL = _rLocInputCtrl.text.trim();
                setState(() {
                  receivingLocations.add(newL);
                  deletedLocations.remove(newL);
                });
                _saveData();
                _syncWithCloud(silent: true);
                _rLocInputCtrl.clear();
              }
            },
          ),
        ]),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: receivingLocations.map((l) {
            final isP = pinnedLocations.contains(l);
            return Chip(
              avatar: IconButton(
                padding: EdgeInsets.zero,
                icon: Icon(isP ? Icons.star : Icons.star_border, size: 16, color: Colors.amber.shade900),
                onPressed: () {
                  setState(() {
                    isP ? pinnedLocations.remove(l) : pinnedLocations.add(l);
                  });
                  _saveData();
                },
              ),
              label: InkWell(
                onTap: () => _renameLocationOrJpDialog(isLocation: true, oldName: l),
                child: Text(l, style: const TextStyle(fontSize: 11)),
              ),
              deleteIcon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
              onDeleted: () => _deleteLocationOrJp(isLocation: true, name: l),
            );
          }).toList(),
        ),
        const Divider(height: 16),

        const Text('Issue Locations (Tap to Edit/Rename | 🗑️ to Delete)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: TextField(controller: _iLocInputCtrl, decoration: const InputDecoration(labelText: 'New Issue Location', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 0)))),
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(Icons.add_circle, color: Colors.green, size: 28),
            onPressed: () {
              if (_iLocInputCtrl.text.isNotEmpty) {
                final newL = _iLocInputCtrl.text.trim();
                setState(() {
                  issueLocations.add(newL);
                  deletedLocations.remove(newL);
                });
                _saveData();
                _syncWithCloud(silent: true);
                _iLocInputCtrl.clear();
              }
            },
          ),
        ]),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: issueLocations.map((l) {
            final isP = pinnedLocations.contains(l);
            return Chip(
              avatar: IconButton(
                padding: EdgeInsets.zero,
                icon: Icon(isP ? Icons.star : Icons.star_border, size: 16, color: Colors.amber.shade900),
                onPressed: () {
                  setState(() {
                    isP ? pinnedLocations.remove(l) : pinnedLocations.add(l);
                  });
                  _saveData();
                },
              ),
              label: InkWell(
                onTap: () => _renameLocationOrJpDialog(isLocation: true, oldName: l),
                child: Text(l, style: const TextStyle(fontSize: 11)),
              ),
              deleteIcon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
              onDeleted: () => _deleteLocationOrJp(isLocation: true, name: l),
            );
          }).toList(),
        ),
        const Divider(height: 16),

        const Text('JP Names (Tap to Edit/Rename | 🗑️ to Delete)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: TextField(controller: _jpInputCtrl, decoration: const InputDecoration(labelText: 'New JP Name', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 0)))),
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(Icons.add_circle, color: Colors.orange, size: 28),
            onPressed: () {
              if (_jpInputCtrl.text.isNotEmpty) {
                final newJ = _jpInputCtrl.text.trim();
                setState(() {
                  jpNames.add(newJ);
                  deletedJpNames.remove(newJ);
                });
                _saveData();
                _syncWithCloud(silent: true);
                _jpInputCtrl.clear();
              }
            },
          ),
        ]),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: jpNames.map((j) {
            final isP = pinnedJpNames.contains(j);
            return Chip(
              avatar: IconButton(
                padding: EdgeInsets.zero,
                icon: Icon(isP ? Icons.star : Icons.star_border, size: 16, color: Colors.amber.shade900),
                onPressed: () {
                  setState(() {
                    isP ? pinnedJpNames.remove(j) : pinnedJpNames.add(j);
                  });
                  _saveData();
                },
              ),
              label: InkWell(
                onTap: () => _renameLocationOrJpDialog(isLocation: false, oldName: j),
                child: Text(j, style: const TextStyle(fontSize: 11)),
              ),
              deleteIcon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
              onDeleted: () => _deleteLocationOrJp(isLocation: false, name: j),
            );
          }).toList(),
        ),
      ],
    );
  }
}
