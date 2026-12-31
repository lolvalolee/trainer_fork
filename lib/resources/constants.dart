/// Числа й рядки, які використовує більш ніж один файл.
///
/// Правило просте: якщо значення зустрічається двічі — воно переїжджає сюди.
/// Якщо один раз — лишається там, де живе, з іменем, що пояснює його зміст.
library;

const String appName = 'PlanFlow';

/// Скільки триває заставка, якщо ініціалізація впоралася швидше. Без цієї
/// нижньої межі логотип встигає лише блимнути.
const Duration splashMinimumDuration = Duration(milliseconds: 800);

const double screenPadding = 20;
const double cardRadius = 16;
