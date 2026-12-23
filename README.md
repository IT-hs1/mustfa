# Product Explorer

A Flutter application for browsing live products from a REST API and saving favorite items locally.

## Project Idea

Product Explorer fetches real product listings from the DummyJSON API and lets users save or remove favorite products inside a local database so they remain stored across app restarts.

## Main Features

- **Live REST API Integration**: Loads products from `https://dummyjson.com/products` using the `http` package.
- **Local Favorites Storage**: Saves and deletes favorite products in a local SQLite database (`sqflite` / `sqflite_common_ffi` on mobile and desktop, with `SharedPreferences` fallback on web).
- **Two-Tab Navigation**: Switch between the live API catalog (`API Items`) and saved items (`SQLite Saved`) using `BottomNavigationBar`.
- **State Updates**: Uses `StatefulWidget` and `setState()` to refresh the UI whenever products load or favorites change.

## Object-Oriented Design

Defined in `lib/main.dart`:

- **Abstraction**: `abstract class BaseItem` defines shared properties (`id`, `title`) and an abstract `toMap()` method.
- **Inheritance & Polymorphism**: `ProductItem` extends `BaseItem` and overrides `toMap()`.
- **Constructors & Helpers**: `ProductItem.fromJson()` parses API responses, `ProductItem.fromMap()` reads saved database rows, `copyWith()` updates favorite state, and `getStatusLabel()` returns the item's status label.

## Setup & Running Instructions

1. Install dependencies:
   ```bash
   flutter pub get
   ```
2. Run the app:
   ```bash
   flutter run
   ```
