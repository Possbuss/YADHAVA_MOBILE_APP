class EmployeeBonusBalance {
  final double salaryAccrued;
  final double bonusAccrued;
  final double salaryBalance;
  final double bonusBalance;
  final double totalBalance;

  const EmployeeBonusBalance({
    required this.salaryAccrued,
    required this.bonusAccrued,
    required this.salaryBalance,
    required this.bonusBalance,
    required this.totalBalance,
  });

  factory EmployeeBonusBalance.fromJson(Map<String, dynamic> json) {
    double value(List<String> keys) {
      for (final key in keys) {
        final raw = json[key] ?? json[_pascalCase(key)];
        if (raw == null) continue;
        final parsed = double.tryParse(raw.toString());
        if (parsed != null) return parsed;
      }
      return 0;
    }

    final salaryBalance =
        value(const ['salaryBalance', 'salaryAvailable', 'availableSalary']);
    final bonusBalance =
        value(const ['bonusBalance', 'bonusAvailable', 'availableBonus']);
    final totalBalance =
        value(const ['totalBalance', 'totalAvailable', 'availableTotal']);

    return EmployeeBonusBalance(
      // The web claim screen uses the weekly/available names while older
      // mobile responses use accrued/balance. Support both contracts.
      salaryAccrued:
          value(const ['salaryAccrued', 'weeklySalaryEarned', 'salaryEarned']),
      bonusAccrued:
          value(const ['bonusAccrued', 'weeklyBonusEarned', 'bonusEarned']),
      salaryBalance: salaryBalance,
      bonusBalance: bonusBalance,
      totalBalance:
          totalBalance == 0 ? salaryBalance + bonusBalance : totalBalance,
    );
  }
}

class EmployeeBonusClaim {
  final String weekStartDate;
  final String weekEndDate;
  final double salaryClaimed;
  final double bonusClaimed;
  final String status;

  const EmployeeBonusClaim({
    required this.weekStartDate,
    required this.weekEndDate,
    required this.salaryClaimed,
    required this.bonusClaimed,
    required this.status,
  });

  factory EmployeeBonusClaim.fromJson(Map<String, dynamic> json) {
    double value(String key) =>
        double.tryParse(
            (json[key] ?? json[_pascalCase(key)] ?? 0).toString()) ??
        0;
    String text(String key) =>
        (json[key] ?? json[_pascalCase(key)] ?? '').toString();
    return EmployeeBonusClaim(
      weekStartDate: text('weekStartDate'),
      weekEndDate: text('weekEndDate'),
      salaryClaimed: value('salaryClaimed'),
      bonusClaimed: value('bonusClaimed'),
      status: text('status'),
    );
  }

  double get totalClaimed => salaryClaimed + bonusClaimed;
}

String _pascalCase(String value) =>
    '${value[0].toUpperCase()}${value.substring(1)}';
