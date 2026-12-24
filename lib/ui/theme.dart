import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Palette : fond calme (clair ou sombre), accents très vifs (violet électrique → rose).
/// Les couleurs neutres suivent le thème : ce sont des getters, à ne pas utiliser dans un `const`.
class AppColors {
  /// Thème sombre actif (piloté par [ThemeSwitcher]).
  static bool dark = false;

  static Color get primary => dark ? const Color(0xFF8C6CFF) : const Color(0xFF6A3DFF);
  static Color get primarySoft => dark ? const Color(0xFF2B2252) : const Color(0xFFEFEAFF);
  static Color get bg => dark ? const Color(0xFF0D0E19) : const Color(0xFFF4F5FB);
  static Color get card => dark ? const Color(0xFF181A2C) : Colors.white;
  static Color get ink => dark ? const Color(0xFFF1F2FA) : const Color(0xFF12142B);
  static Color get muted => dark ? const Color(0xFF9A9EBB) : const Color(0xFF7C809B);
  static Color get line => dark ? const Color(0xFF2A2D46) : const Color(0xFFECEEF6);
  static Color get redBg => dark ? const Color(0xFF3B1826) : const Color(0xFFFFE8EE);
  static Color get greenBg => dark ? const Color(0xFF0F3329) : const Color(0xFFDDF8EE);

  // Accents : identiques dans les deux thèmes.
  static const Color pink = Color(0xFFFF3D8B);
  static const Color orange = Color(0xFFFF8A3D);
  static const Color yellow = Color(0xFFFFB800);
  static const Color cyan = Color(0xFF18C5F5);
  static const Color blue = Color(0xFF3D7BFF);
  static const Color red = Color(0xFFFF4069);
  static const Color green = Color(0xFF00C48C);
}

class AppGradients {
  static const LinearGradient hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF5B2EFF), Color(0xFF9B3DFF), Color(0xFFFF3D8B)],
    stops: [0, 0.55, 1],
  );
  static const LinearGradient primary = LinearGradient(colors: [Color(0xFF6A3DFF), Color(0xFFB03DFF)]);
  static const LinearGradient income = LinearGradient(colors: [Color(0xFF00C48C), Color(0xFF18C5F5)]);
  static const LinearGradient expense = LinearGradient(colors: [Color(0xFFFF4069), Color(0xFFFF8A3D)]);
  static const LinearGradient budget = LinearGradient(colors: [Color(0xFF6A3DFF), Color(0xFFFF3D8B)]);
  static const LinearGradient over = LinearGradient(colors: [Color(0xFFFF4069), Color(0xFFFF8A3D)]);
}

/// Couleur de catégorie ravivée (les couleurs enregistrées en base restent inchangées).
/// Les gris restent gris.
Color vivid(int argb) {
  final hsl = HSLColor.fromColor(Color(argb));
  if (hsl.saturation < 0.25) return Color(argb);
  return hsl
      .withSaturation(math.max(hsl.saturation, 0.85))
      .withLightness(hsl.lightness.clamp(0.50, 0.60))
      .toColor();
}

/// Dégradé d'une pastille de catégorie : un peu plus clair en haut à gauche.
LinearGradient tintGradient(Color c) {
  final hsl = HSLColor.fromColor(c);
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      hsl.withLightness(math.min(hsl.lightness + 0.12, 0.78)).withHue((hsl.hue + 12) % 360).toColor(),
      c,
    ],
  );
}

/// Ombre douce et teintée des cartes (plus sombre et neutre en thème sombre).
List<BoxShadow> softShadow([Color? color]) => AppColors.dark
    ? [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 8))]
    : [
        BoxShadow(color: (color ?? AppColors.primary).withValues(alpha: 0.07), blurRadius: 24, offset: const Offset(0, 10)),
        BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 4, offset: const Offset(0, 1)),
      ];

/// Chiffres à chasse fixe : les montants animés ne « dansent » pas.
const List<FontFeature> tabular = [FontFeature.tabularFigures()];

const Map<String, IconData> categoryIcons = {
  'account_balance_rounded': Icons.account_balance_rounded,
  'account_balance_wallet_rounded': Icons.account_balance_wallet_rounded,
  'bakery_dining_rounded': Icons.bakery_dining_rounded,
  'beach_access_rounded': Icons.beach_access_rounded,
  'bolt_rounded': Icons.bolt_rounded,
  'build_rounded': Icons.build_rounded,
  'call_received_rounded': Icons.call_received_rounded,
  'car_rental_rounded': Icons.car_rental_rounded,
  'car_repair_rounded': Icons.car_repair_rounded,
  'card_giftcard_rounded': Icons.card_giftcard_rounded,
  'category_rounded': Icons.category_rounded,
  'celebration_rounded': Icons.celebration_rounded,
  'chair_rounded': Icons.chair_rounded,
  'checkroom_rounded': Icons.checkroom_rounded,
  'child_care_rounded': Icons.child_care_rounded,
  'cloud_rounded': Icons.cloud_rounded,
  'code_rounded': Icons.code_rounded,
  'content_cut_rounded': Icons.content_cut_rounded,
  'credit_card_rounded': Icons.credit_card_rounded,
  'devices_rounded': Icons.devices_rounded,
  'directions_bike_rounded': Icons.directions_bike_rounded,
  'directions_bus_rounded': Icons.directions_bus_rounded,
  'directions_car_rounded': Icons.directions_car_rounded,
  'download_rounded': Icons.download_rounded,
  'family_restroom_rounded': Icons.family_restroom_rounded,
  'fastfood_rounded': Icons.fastfood_rounded,
  'favorite_rounded': Icons.favorite_rounded,
  'fitness_center_rounded': Icons.fitness_center_rounded,
  'flight_rounded': Icons.flight_rounded,
  'format_paint_rounded': Icons.format_paint_rounded,
  'gavel_rounded': Icons.gavel_rounded,
  'health_and_safety_rounded': Icons.health_and_safety_rounded,
  'help_outline_rounded': Icons.help_outline_rounded,
  'home_rounded': Icons.home_rounded,
  'home_work_rounded': Icons.home_work_rounded,
  'hotel_rounded': Icons.hotel_rounded,
  'label_rounded': Icons.label_rounded,
  'live_tv_rounded': Icons.live_tv_rounded,
  'local_atm_rounded': Icons.local_atm_rounded,
  'local_bar_rounded': Icons.local_bar_rounded,
  'local_cafe_rounded': Icons.local_cafe_rounded,
  'local_fire_department_rounded': Icons.local_fire_department_rounded,
  'local_gas_station_rounded': Icons.local_gas_station_rounded,
  'local_grocery_store_rounded': Icons.local_grocery_store_rounded,
  'local_parking_rounded': Icons.local_parking_rounded,
  'local_pharmacy_rounded': Icons.local_pharmacy_rounded,
  'local_police_rounded': Icons.local_police_rounded,
  'local_taxi_rounded': Icons.local_taxi_rounded,
  'medical_services_rounded': Icons.medical_services_rounded,
  'menu_book_rounded': Icons.menu_book_rounded,
  'more_horiz_rounded': Icons.more_horiz_rounded,
  'music_note_rounded': Icons.music_note_rounded,
  'palette_rounded': Icons.palette_rounded,
  'percent_rounded': Icons.percent_rounded,
  'pets_rounded': Icons.pets_rounded,
  'real_estate_agent_rounded': Icons.real_estate_agent_rounded,
  'receipt_long_rounded': Icons.receipt_long_rounded,
  'replay_rounded': Icons.replay_rounded,
  'request_quote_rounded': Icons.request_quote_rounded,
  'restaurant_rounded': Icons.restaurant_rounded,
  'savings_rounded': Icons.savings_rounded,
  'school_rounded': Icons.school_rounded,
  'shield_rounded': Icons.shield_rounded,
  'shopping_bag_rounded': Icons.shopping_bag_rounded,
  'shopping_cart_rounded': Icons.shopping_cart_rounded,
  'smartphone_rounded': Icons.smartphone_rounded,
  'spa_rounded': Icons.spa_rounded,
  'sports_esports_rounded': Icons.sports_esports_rounded,
  'sports_soccer_rounded': Icons.sports_soccer_rounded,
  'star_rounded': Icons.star_rounded,
  'subscriptions_rounded': Icons.subscriptions_rounded,
  'swap_horiz_rounded': Icons.swap_horiz_rounded,
  'theater_comedy_rounded': Icons.theater_comedy_rounded,
  'thumb_up_rounded': Icons.thumb_up_rounded,
  'toll_rounded': Icons.toll_rounded,
  'toys_rounded': Icons.toys_rounded,
  'train_rounded': Icons.train_rounded,
  'trending_up_rounded': Icons.trending_up_rounded,
  'umbrella_rounded': Icons.umbrella_rounded,
  'visibility_rounded': Icons.visibility_rounded,
  'water_drop_rounded': Icons.water_drop_rounded,
  'wifi_rounded': Icons.wifi_rounded,
  'work_rounded': Icons.work_rounded,
  'yard_rounded': Icons.yard_rounded,
  'home': Icons.home_rounded,
  'cart': Icons.shopping_cart_rounded,
  'restaurant': Icons.restaurant_rounded,
  'car': Icons.directions_car_rounded,
  'subscriptions': Icons.subscriptions_rounded,
  'bag': Icons.shopping_bag_rounded,
  'health': Icons.medical_services_rounded,
  'leisure': Icons.sports_esports_rounded,
  'bank': Icons.account_balance_rounded,
  'gov': Icons.gavel_rounded,
  'cash': Icons.local_atm_rounded,
  'transfer': Icons.swap_horiz_rounded,
  'other': Icons.more_horiz_rounded,
  'work': Icons.work_rounded,
  'refund': Icons.replay_rounded,
  'income': Icons.savings_rounded,
  'pets': Icons.pets_rounded,
  'school': Icons.school_rounded,
  'gift': Icons.card_giftcard_rounded,
  'travel': Icons.flight_rounded,
  'sport': Icons.fitness_center_rounded,
  'phone': Icons.smartphone_rounded,
  'kids': Icons.child_care_rounded,
  'beauty': Icons.spa_rounded,
};

/// Icônes proposées à la création d'une catégorie.
const List<String> pickableIcons = [
  'home_rounded',
  'shopping_cart_rounded',
  'restaurant_rounded',
  'directions_car_rounded',
  'flight_rounded',
  'local_cafe_rounded',
  'checkroom_rounded',
  'devices_rounded',
  'sports_esports_rounded',
  'fitness_center_rounded',
  'pets_rounded',
  'school_rounded',
  'child_care_rounded',
  'card_giftcard_rounded',
  'spa_rounded',
  'medical_services_rounded',
  'work_rounded',
  'savings_rounded',
  'music_note_rounded',
  'directions_bike_rounded',
  'smartphone_rounded',
  'local_bar_rounded',
  'beach_access_rounded',
  'category_rounded',
];

const List<int> categoryColors = [
  0xFF3D7BFF, 0xFFFF3D6E, 0xFFFFB800, 0xFF00BFA6, 0xFF8A3DFF, 0xFFFF4FB8,
  0xFF18C5F5, 0xFFFF7A2F, 0xFFC9853D, 0xFF5B6CFF, 0xFF16C964, 0xFF90A4AE,
];

IconData iconFor(String key) => categoryIcons[key] ?? Icons.label_rounded;

const String appFont = 'Jakarta';

/// Thème Material assorti à [AppColors] (lit [AppColors.dark]).
ThemeData buildTheme() {
  final dark = AppColors.dark;
  final primary = AppColors.primary, bg = AppColors.bg, card = AppColors.card, ink = AppColors.ink;
  final muted = AppColors.muted, line = AppColors.line;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF6A3DFF),
    brightness: dark ? Brightness.dark : Brightness.light,
  ).copyWith(
    primary: primary,
    onPrimary: Colors.white,
    secondary: AppColors.pink,
    surface: card,
    onSurface: ink,
    onSurfaceVariant: muted,
    outline: line,
    error: AppColors.red,
  );
  final shape16 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  const btnText = TextStyle(fontFamily: appFont, fontWeight: FontWeight.w700, fontSize: 15);
  final overlay = dark
      ? SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: bg,
          systemNavigationBarIconBrightness: Brightness.light,
        )
      : SystemUiOverlayStyle.dark.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: bg,
          systemNavigationBarIconBrightness: Brightness.dark,
        );
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: appFont,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    canvasColor: card,
    cardColor: card,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 20,
      systemOverlayStyle: overlay,
      titleTextStyle:
          TextStyle(fontFamily: appFont, fontSize: 28, fontWeight: FontWeight.w800, color: ink, letterSpacing: -0.6),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        shape: shape16,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: btnText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: primary,
        shape: shape16,
        side: BorderSide(color: line, width: 1.5),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        textStyle: btnText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: primary, shape: shape16, textStyle: btnText),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: TextStyle(fontFamily: appFont, fontSize: 20, fontWeight: FontWeight.w800, color: ink),
      contentTextStyle: TextStyle(fontFamily: appFont, fontSize: 15, color: ink, height: 1.4),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: bg,
      hintStyle: TextStyle(color: muted),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: primary, width: 2)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? primary : line),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: TextStyle(fontFamily: appFont, fontSize: 15, fontWeight: FontWeight.w600, color: ink),
      subtitleTextStyle: TextStyle(fontFamily: appFont, fontSize: 13, color: muted),
      iconColor: muted,
      textColor: ink,
    ),
    iconTheme: IconThemeData(color: ink),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF2A2D46) : const Color(0xFF12142B),
      contentTextStyle: const TextStyle(fontFamily: appFont, color: Colors.white, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    ),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
    }),
  );
}
