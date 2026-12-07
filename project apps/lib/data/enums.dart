enum RoutineCategory { personal, business, office, prayer, gym, food, sleep, health, wife, other }

enum TaskPriority { high, medium, low }

enum TaskStatus { pending, inProgress, completed, cancelled }

String categoryLabel(String c) => c == 'wife' ? 'Wife Time' : c[0].toUpperCase() + c.substring(1);
