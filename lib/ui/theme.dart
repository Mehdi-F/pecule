import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Style « Billet » : papier de sécurité, encre, et les couleurs des billets en euros.
/// Les couleurs neutres suivent le thème (clair / sombre) : ce sont des getters, jamais dans un `const`.
class AppColors {
  /// Thème sombre actif (piloté par [ThemeSwitcher]).
  static bool dark = false;

  /// Papier (fond des écrans).
  static Color get bg => dark ? const Color(0xFF10171B) : const Color(0xFFE7ECE4);
  /// Talons, fiches, listes posées sur le papier.
  static Color get card => dark ? const Color(0xFF172126) : const Color(0xFFF3F6F1);
  /// Fond du billet (bandeau du solde), pastilles sélectionnées.
  static Color get panel => dark ? const Color(0xFF1E2B32) : const Color(0xFFD8E2DA);
  static Color get ink => dark ? const Color(0xFFE3E9E3) : const Color(0xFF1B2A33);
  static Color get muted => dark ? const Color(0xFF9BAAA3) : const Color(0xFF4C5C55);
  static Color get line => dark ? const Color(0xFF26343B) : const Color(0xFFCDD6CE);
  static Color get lineStrong => dark ? const Color(0xFF34444C) : const Color(0xFFB9C4BB);
  /// Encre bleue du billet de 20 € : liens, sélection, courbes.
  static Color get primary => dark ? const Color(0xFF7FA6D6) : const Color(0xFF3A6EA8);
  static Color get primarySoft => dark ? const Color(0xFF1D2C3D) : const Color(0xFFDCE5EE);
  static Color get redBg => dark ? const Color(0xFF3A201D) : const Color(0xFFF2DEDA);
  static Color get greenBg => dark ? const Color(0xFF16301F) : const Color(0xFFDCEBDF);

  // Couleurs des billets (identiques dans les deux thèmes).
  static const Color grey = Color(0xFF7E8A90); // 5 €
  static const Color red = Color(0xFFC2473D); // 10 €
  static const Color blue = Color(0xFF3A6EA8); // 20 €
  static const Color orange = Color(0xFFD9822B); // 50 €
  static const Color green = Color(0xFF3E8C5C); // 100 €
  static const Color yellow = Color(0xFFB8932C); // 200 €
  static const Color pink = Color(0xFF7A5A9E); // 500 € (violet)
  static const Color cyan = Color(0xFF3C8D96);
}

/// Les sept couleurs des billets, du 5 € au 500 €.
const List<Color> noteColors = [
  AppColors.grey, AppColors.red, AppColors.blue, AppColors.orange, AppColors.green, AppColors.yellow, AppColors.pink,
];

/// Couleur de billet la plus proche de la couleur d'une catégorie (celle enregistrée en base
/// reste inchangée) : rouge, orange, ocre, vert, bleu, violet, ou gris si elle est terne.
Color noteColor(int argb) {
  final hsl = HSLColor.fromColor(Color(argb));
  if (hsl.saturation < 0.22) return AppColors.grey;
  final h = hsl.hue;
  if (h < 18 || h >= 335) return AppColors.red;
  if (h < 40) return AppColors.orange;
  if (h < 68) return AppColors.yellow;
  if (h < 165) return AppColors.green;
  if (h < 195) return AppColors.cyan;
  if (h < 250) return AppColors.blue;
  if (h < 335) return AppColors.pink;
  return AppColors.red;
}

/// Teinte plus claire (encre diluée) d'une couleur de billet, pour les fonds.
Color wash(Color c, [double amount = 0.16]) => Color.alphaBlend(c.withValues(alpha: amount), AppColors.card);

/// Les cartes du style Billet n'ont pas d'ombre : un filet suffit. Gardé pour les anciens appels.
List<BoxShadow> softShadow([Color? color]) => const [];

/// Chiffres à chasse fixe : les montants qui changent ne « dansent » pas.
const List<FontFeature> tabular = [FontFeature.tabularFigures()];

/// Police du texte.
const String appFont = 'Hanken';

/// Police des montants et des titres (étroite, comme les chiffres d'un billet).
const String displayFont = 'BigShoulders';

/// Montant ou titre en Big Shoulders.
TextStyle display(double size, {FontWeight weight = FontWeight.w800, Color? color, double height = 1}) => TextStyle(
      fontFamily: displayFont,
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: 0.2,
      color: color ?? AppColors.ink,
    );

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
  0xFF7E8A90, 0xFFC2473D, 0xFF3A6EA8, 0xFFD9822B, 0xFF3E8C5C, 0xFFB8932C, 0xFF7A5A9E, 0xFF3C8D96,
];

IconData iconFor(String key) => categoryIcons[key] ?? Icons.label_rounded;

/// Thème Material assorti à [AppColors] (lit [AppColors.dark]).
ThemeData buildTheme() {
  final dark = AppColors.dark;
  final primary = AppColors.primary, bg = AppColors.bg, card = AppColors.card, ink = AppColors.ink;
  final muted = AppColors.muted, line = AppColors.line;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.blue,
    brightness: dark ? Brightness.dark : Brightness.light,
  ).copyWith(
    primary: ink,
    onPrimary: bg,
    secondary: primary,
    surface: card,
    onSurface: ink,
    onSurfaceVariant: muted,
    outline: line,
    error: AppColors.red,
  );
  final shape6 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(6));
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
    splashFactory: InkRipple.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 20,
      systemOverlayStyle: overlay,
      titleTextStyle: TextStyle(fontFamily: displayFont, fontSize: 30, fontWeight: FontWeight.w800, color: ink, letterSpacing: 0.3),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ink,
        foregroundColor: bg,
        shape: shape6,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: btnText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        shape: shape6,
        side: BorderSide(color: AppColors.lineStrong, width: 1.2),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        textStyle: btnText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: primary, shape: shape6, textStyle: btnText),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: AppColors.lineStrong)),
      titleTextStyle: TextStyle(fontFamily: displayFont, fontSize: 26, fontWeight: FontWeight.w800, color: ink),
      contentTextStyle: TextStyle(fontFamily: appFont, fontSize: 15, color: ink, height: 1.4),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(10))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: bg,
      hintStyle: TextStyle(color: muted),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: primary, width: 2)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? bg : AppColors.lineStrong),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ink : AppColors.panel),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ink : AppColors.lineStrong),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: TextStyle(fontFamily: appFont, fontSize: 15, fontWeight: FontWeight.w600, color: ink),
      subtitleTextStyle: TextStyle(fontFamily: appFont, fontSize: 13, color: muted),
      iconColor: muted,
      textColor: ink,
    ),
    iconTheme: IconThemeData(color: ink),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: ink),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF2B3A42) : const Color(0xFF1B2A33),
      contentTextStyle: const TextStyle(fontFamily: appFont, color: Color(0xFFF3F6F1), fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    ),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
    }),
  );
}
