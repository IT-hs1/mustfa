import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: HomeScreen(),
    );
  }
}

// ==========================================
// 1. OBJECT ORIENTED PROGRAMMING (MODELS)
// ==========================================

abstract class BaseItem {
  final int id;
  final String title;

  BaseItem({
    required this.id,
    required this.title,
  });

  Map<String, dynamic> toMap();
}

class ProductItem extends BaseItem {
  final String category;
  final double price;
  final String thumbnail;
  final bool isFavorite;

  ProductItem({
    required super.id,
    required super.title,
    required this.category,
    required this.price,
    required this.thumbnail,
    this.isFavorite = false,
  });

  factory ProductItem.fromJson(Map<String, dynamic> json) {
    return ProductItem(
      id: json['id'] ?? 0,
      title: json['title'] ?? '',
      category: json['category'] ?? 'General',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      thumbnail: json['thumbnail'] ?? '',
    );
  }

  factory ProductItem.fromMap(Map<String, dynamic> map) {
    return ProductItem(
      id: map['id'] ?? 0,
      title: map['title'] ?? '',
      category: map['category'] ?? 'General',
      price: (map['price'] as num?)?.toDouble() ?? 0.0,
      thumbnail: map['thumbnail'] ?? '',
      isFavorite: true,
    );
  }

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'category': category,
      'price': price,
      'thumbnail': thumbnail,
    };
  }

  ProductItem copyWith({bool? isFavorite}) {
    return ProductItem(
      id: id,
      title: title,
      category: category,
      price: price,
      thumbnail: thumbnail,
      isFavorite: isFavorite ?? this.isFavorite,
    );
  }

  String getStatusLabel() {
    return isFavorite ? 'Saved' : 'Catalog Item';
  }
}


class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._internal();
  static Database? _db;

  DatabaseHelper._internal();

  Future<Database?> get database async {
    if (kIsWeb) return null;
    _db ??= await openDatabase(
      p.join(await getDatabasesPath(), 'app_products.db'),
      version: 1,
      onCreate: (db, version) {
        return db.execute('''
          CREATE TABLE favorites (
            id INTEGER PRIMARY KEY,
            title TEXT,
            category TEXT,
            price REAL,
            thumbnail TEXT
          )
        ''');
      },
    );
    return _db;
  }

  Future<void> saveFavorite(ProductItem item) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('favs') ?? [];
      list.removeWhere(
          (s) => jsonDecode(s)['id'].toString() == item.id.toString());
      list.add(jsonEncode(item.toMap()));
      await prefs.setStringList('favs', list);
    } else {
      final db = await database;
      await db!.insert(
        'favorites',
        item.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<List<ProductItem>> getFavorites() async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('favs') ?? [];
      return list.map((s) => ProductItem.fromMap(jsonDecode(s))).toList();
    } else {
      final db = await database;
      final maps = await db!.query('favorites');
      return maps.map((m) => ProductItem.fromMap(m)).toList();
    }
  }

  Future<void> deleteFavorite(int id) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('favs') ?? [];
      list.removeWhere(
          (s) => jsonDecode(s)['id'].toString() == id.toString());
      await prefs.setStringList('favs', list);
    } else {
      final db = await database;
      await db!.delete('favorites', where: 'id = ?', whereArgs: [id]);
    }
  }

  Future<bool> isItemFavorite(int id) async {
    final list = await getFavorites();
    return list.any((e) => e.id == id);
  }
}


class ApiService {
  bool hasLoaded = false;

  Future<List<ProductItem>> fetchProducts() async {
    hasLoaded = false;
    final response =
        await http.get(Uri.parse('https://dummyjson.com/products'));
    if (response.statusCode == 200) {
      hasLoaded = true;
      return parseProducts(response.body);
    }
    throw Exception('Error loading API');
  }

  List<ProductItem> parseProducts(String body) {
    final data = json.decode(body);
    final List products = data['products'] ?? [];
    return products.map((e) => ProductItem.fromJson(e)).toList();
  }
}


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ApiService _api = ApiService();
  final DatabaseHelper _db = DatabaseHelper.instance;

  List<ProductItem> _allProducts = [];
  List<ProductItem> _favorites = [];
  bool _isLoading = true;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final apiProducts = await _api.fetchProducts();
      final favList = await _db.getFavorites();
      final favIds = favList.map((e) => e.id).toSet();

      if (mounted) {
        setState(() {
          _favorites = favList;
          _allProducts = apiProducts
              .map((p) => p.copyWith(isFavorite: favIds.contains(p.id)))
              .toList();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _toggleFavorite(ProductItem item) async {
    final isFav = await _db.isItemFavorite(item.id);
    if (isFav) {
      await _db.deleteFavorite(item.id);
    } else {
      await _db.saveFavorite(item);
    }
    await _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final currentList = _tabIndex == 0 ? _allProducts : _favorites;

    return Scaffold(
      appBar: AppBar(
        title:
            Text(_tabIndex == 0 ? 'Explore API Products' : 'SQLite Saved Items'),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : currentList.isEmpty
              ? const Center(child: Text('No items found'))
              : ListView.builder(
                  itemCount: currentList.length,
                  itemBuilder: (context, index) {
                    final item = currentList[index];
                    return Card(
                      margin:
                          const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      child: ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.network(
                            item.thumbnail,
                            width: 50,
                            height: 50,
                            fit: BoxFit.cover,
                            errorBuilder: (ctx, err, stack) =>
                                const Icon(Icons.shopping_bag),
                          ),
                        ),
                        title: Text(item.title, maxLines: 1),
                        subtitle: Text('\$${item.price} • ${item.category}'),
                        trailing: IconButton(
                          icon: Icon(
                            item.isFavorite
                                ? Icons.favorite
                                : Icons.favorite_border,
                            color: item.isFavorite ? Colors.red : null,
                          ),
                          onPressed: () => _toggleFavorite(item),
                        ),
                      ),
                    );
                  },
                ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tabIndex,
        onTap: (index) => setState(() => _tabIndex = index),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.shop), label: 'API Items'),
          BottomNavigationBarItem(
              icon: Icon(Icons.favorite), label: 'SQLite Saved'),
        ],
      ),
    );
  }
}
