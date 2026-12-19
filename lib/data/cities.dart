import 'dart:ui' show Color;

/// Keep in step with the city lists in supabase/schema.sql.
const kCities = [
  'Lahore',
  'Karachi',
  'Islamabad',
  'Faisalabad',
  'Multan',
  'Peshawar',
  'Quetta',
  'Other',
];

/// Cities with their own battles. "Other" has none, so nobody can start an "Other only" battle.
const kBattleCities = [
  'Lahore',
  'Karachi',
  'Islamabad',
  'Faisalabad',
  'Multan',
  'Peshawar',
  'Quetta',
];

/// One city's share of a battle.
typedef CitySplit = ({String city, int votesA, int votesB});

/// One city's total in the weekly City War.
typedef CityWar = ({String city, int votes, int voters});

/// Each city's team colour in the City War and on the coffee board. Lime is never used here:
/// it marks "you".
const _cityColors = <String, Color>{
  'Lahore': Color(0xFFFF5A2E),
  'Karachi': Color(0xFF4C7CFF),
  'Islamabad': Color(0xFF2BB3A3),
  'Faisalabad': Color(0xFFE9B42E),
  'Multan': Color(0xFFF2A7B8),
  'Peshawar': Color(0xFF9AD0F5),
  'Quetta': Color(0xFFFF8A3D),
};

Color cityColor(String city) => _cityColors[city] ?? const Color(0xFF8F8A7E);
