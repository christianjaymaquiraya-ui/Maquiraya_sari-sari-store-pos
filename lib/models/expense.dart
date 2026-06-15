class Expense {
  final int? id;
  final DateTime timestamp;
  final String description;
  final double amount;

  const Expense({
    this.id,
    required this.timestamp,
    required this.description,
    required this.amount,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'description': description,
        'amount': amount,
      };

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as int?,
        timestamp: DateTime.parse(m['timestamp'] as String),
        description: m['description'] as String,
        amount: (m['amount'] as num).toDouble(),
      );
}
