import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../models/calculation_result.dart';
import '../models/rates_config.dart';

/// Formats INR currency cleanly in Indian numbering system (`₹1,00,000`).
String formatInr(num amount, {int decimals = 0}) {
  final formatter = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: decimals,
  );
  return formatter.format(amount);
}

class RdResult {
  const RdResult({
    required this.monthlyDeposit,
    required this.months,
    required this.interestRate,
    required this.totalDeposited,
    required this.interestEarned,
    required this.maturityValue,
    required this.advanceMonths,
    required this.advanceRebate,
    required this.defaultMonths,
    required this.defaultFee,
    required this.isDiscontinuedRisk,
    required this.netImmediatePayable,
  });

  final double monthlyDeposit;
  final int months;
  final double interestRate;
  final double totalDeposited;
  final double interestEarned;
  final double maturityValue;
  final int advanceMonths;
  final double advanceRebate;
  final int defaultMonths;
  final double defaultFee;
  final bool isDiscontinuedRisk;
  final double netImmediatePayable;

  CalculationSummary toSummary() {
    final notesEn = <String>[
      'Compounded quarterly per Department of Posts RD rules.',
    ];
    final notesOr = <String>[
      'ଡାକ ବିଭାଗ ଆରଡି ନିୟମ ଅନୁଯାୟୀ ତ୍ରୈମାସିକ ଚକ୍ରବୃଦ୍ଧି ସୁଧ।',
    ];
    if (isDiscontinuedRisk) {
      notesEn.add('Warning: More than 4 defaults discontinuates the RD account (needs revival).');
      notesOr.add('ସତର୍କତା: ୪ ରୁ ଅଧିକ ଡିଫଲ୍ଟ ହେଲେ ଆରଡି ଖାତା ବନ୍ଦ ହୋଇଯାଏ।');
    }
    return CalculationSummary(
      titleEn: '5-Year Recurring Deposit (RD)',
      titleOr: '୫-ବର୍ଷୀୟ ରେକରିଂ ଡିପୋଜିଟ୍ (RD)',
      subtitleEn: '${formatInr(monthlyDeposit)}/month for $months months',
      subtitleOr: 'ମାସିକ ${formatInr(monthlyDeposit)} ($months ମାସ)',
      rateBadge: '${interestRate.toStringAsFixed(1)}% p.a.',
      youPayLabelEn: 'Total Deposit',
      youPayLabelOr: 'ମୋଟ ଜମା',
      youPayDisplay: formatInr(totalDeposited),
      youGetLabelEn: 'Maturity Value',
      youGetLabelOr: 'ପରିପକ୍ୱତା ରାଶି',
      youGetDisplay: formatInr(maturityValue.round()),
      gainLabelEn: 'Interest Earned',
      gainLabelOr: 'ମୋଟ ସୁଧ',
      gainDisplay: '+${formatInr(interestEarned.round())}',
      tenureDisplayEn: '5 Years ($months Months)',
      tenureDisplayOr: '୫ ବର୍ଷ ($months ମାସ)',
      breakdownRows: [
        BreakdownRow(
          labelEn: 'Monthly Deposit',
          labelOr: 'ମାସିକ ଜମା',
          value: formatInr(monthlyDeposit),
        ),
        BreakdownRow(
          labelEn: 'Total Principal ($months mos)',
          labelOr: 'ମୋଟ ମୂଳଧନ ($months ମାସ)',
          value: formatInr(totalDeposited),
        ),
        BreakdownRow(
          labelEn: 'Interest Earned (${interestRate.toStringAsFixed(1)}%)',
          labelOr: 'ଅର୍ଜିତ ସୁଧ (${interestRate.toStringAsFixed(1)}%)',
          value: formatInr(interestEarned.round()),
        ),
        BreakdownRow(
          labelEn: 'Maturity Value',
          labelOr: 'ପରିପକ୍ୱତା ମୂଲ୍ୟ',
          value: formatInr(maturityValue.round()),
          isHighlighted: true,
        ),
        if (advanceMonths > 0) ...[
          BreakdownRow(
            labelEn: 'Advance Rebate ($advanceMonths mos)',
            labelOr: 'ଅଗ୍ରୀମ ରିହାତି ($advanceMonths ମାସ)',
            value: '-${formatInr(advanceRebate, decimals: 2)}',
          ),
          BreakdownRow(
            labelEn: 'Net Advance Payable',
            labelOr: 'ନିଟ୍ ଅଗ୍ରୀମ ଦେୟ',
            value: formatInr(netImmediatePayable, decimals: 2),
          ),
        ],
        if (defaultMonths > 0)
          BreakdownRow(
            labelEn: 'Default Revival Fee ($defaultMonths mos)',
            labelOr: 'ଡିଫଲ୍ଟ ଫି ($defaultMonths ମାସ)',
            value: formatInr(defaultFee, decimals: 2),
          ),
      ],
      notesEn: notesEn,
      notesOr: notesOr,
    );
  }
}

class YearlyBreakdownRow {
  const YearlyBreakdownRow({
    required this.year,
    required this.openingBalance,
    required this.deposit,
    required this.interest,
    required this.closingBalance,
  });

  final int year;
  final double openingBalance;
  final double deposit;
  final double interest;
  final double closingBalance;
}

class SsaPpfResult {
  const SsaPpfResult({
    required this.isSsa,
    required this.depositInput,
    required this.isMonthlyDeposit,
    required this.interestRate,
    required this.depositYears,
    required this.maturityYears,
    required this.totalDeposited,
    required this.totalInterest,
    required this.maturityValue,
    required this.yearlyBreakdown,
    required this.warningsEn,
    required this.warningsOr,
  });

  final bool isSsa;
  final double depositInput;
  final bool isMonthlyDeposit;
  final double interestRate;
  final int depositYears;
  final int maturityYears;
  final double totalDeposited;
  final double totalInterest;
  final double maturityValue;
  final List<YearlyBreakdownRow> yearlyBreakdown;
  final List<String> warningsEn;
  final List<String> warningsOr;

  CalculationSummary toSummary() {
    final annualAmt = isMonthlyDeposit ? depositInput * 12 : depositInput;
    final titleEn = isSsa
        ? 'Sukanya Samriddhi Account (SSA)'
        : 'Public Provident Fund (PPF)';
    final titleOr = isSsa
        ? 'ସୁକନ୍ୟା ସମୃଦ୍ଧି ଯୋଜନା (SSA)'
        : 'ପବ୍ଲିକ୍ ପ୍ରୋଭିଡେଣ୍ଟ ଫଣ୍ଡ୍ (PPF)';
    return CalculationSummary(
      titleEn: titleEn,
      titleOr: titleOr,
      subtitleEn: isMonthlyDeposit
          ? '${formatInr(depositInput)}/month (${formatInr(annualAmt)}/yr)'
          : '${formatInr(annualAmt)}/year',
      subtitleOr: isMonthlyDeposit
          ? 'ମାସିକ ${formatInr(depositInput)} (ବାର୍ଷିକ ${formatInr(annualAmt)})'
          : 'ବାର୍ଷିକ ${formatInr(annualAmt)}',
      rateBadge: '${interestRate.toStringAsFixed(1)}% p.a.',
      youPayLabelEn: 'Total Invested ($depositYears yrs)',
      youPayLabelOr: 'ମୋଟ ଜମା ($depositYears ବର୍ଷ)',
      youPayDisplay: formatInr(totalDeposited),
      youGetLabelEn: 'Maturity ($maturityYears yrs)',
      youGetLabelOr: 'ପରିପକ୍ୱତା ($maturityYears ବର୍ଷ)',
      youGetDisplay: formatInr(maturityValue.round()),
      gainLabelEn: 'Compound Interest',
      gainLabelOr: 'ଚକ୍ରବୃଦ୍ଧି ସୁଧ',
      gainDisplay: '+${formatInr(totalInterest.round())}',
      tenureDisplayEn: isSsa
          ? '15-Yr Deposit • 21-Yr Maturity'
          : '$maturityYears Years',
      tenureDisplayOr: isSsa
          ? '୧୫ ବର୍ଷ ଜମା • ୨୧ ବର୍ଷ ପରିପକ୍ୱତା'
          : '$maturityYears ବର୍ଷ',
      breakdownRows: [
        BreakdownRow(
          labelEn: 'Annual Deposit (Years 1-$depositYears)',
          labelOr: 'ବାର୍ଷିକ ଜମା (୧-$depositYears ବର୍ଷ)',
          value: formatInr(annualAmt),
        ),
        BreakdownRow(
          labelEn: 'Total Deposited',
          labelOr: 'ମୋଟ ଜମା ରାଶି',
          value: formatInr(totalDeposited),
        ),
        BreakdownRow(
          labelEn: 'Total Interest (${interestRate.toStringAsFixed(1)}%)',
          labelOr: 'ମୋଟ ସୁଧ (${interestRate.toStringAsFixed(1)}%)',
          value: formatInr(totalInterest.round()),
        ),
        BreakdownRow(
          labelEn: 'Maturity Value',
          labelOr: 'ପରିପକ୍ୱତା ରାଶି',
          value: formatInr(maturityValue.round()),
          isHighlighted: true,
        ),
      ],
      scheduleHeadersEn: const ['Year', 'Deposit', 'Interest', 'Balance'],
      scheduleHeadersOr: const ['ବର୍ଷ', 'ଜମା', 'ସୁଧ', 'ମୋଟ ଜମା'],
      scheduleRows: yearlyBreakdown
          .map(
            (r) => [
              'Yr ${r.year}',
              formatInr(r.deposit.round()),
              formatInr(r.interest.round()),
              formatInr(r.closingBalance.round()),
            ],
          )
          .toList(),
      notesEn: warningsEn,
      notesOr: warningsOr,
    );
  }
}

class TdResult {
  const TdResult({
    required this.principal,
    required this.tenureYears,
    required this.interestRate,
    required this.annualInterestPayout,
    required this.totalInterest,
    required this.totalReturn,
  });

  final double principal;
  final int tenureYears;
  final double interestRate;
  final double annualInterestPayout;
  final double totalInterest;
  final double totalReturn;

  CalculationSummary toSummary() {
    return CalculationSummary(
      titleEn: '$tenureYears-Year Time Deposit (TD)',
      titleOr: '$tenureYears-ବର୍ଷୀୟ ଟାଇମ୍ ଡିପୋଜିଟ୍ (TD)',
      subtitleEn: 'Principal ${formatInr(principal)} • Annual Payout',
      subtitleOr: 'ମୂଳଧନ ${formatInr(principal)} • ବାର୍ଷିକ ସୁଧ',
      rateBadge: '${interestRate.toStringAsFixed(1)}% p.a.',
      youPayLabelEn: 'One-time Deposit',
      youPayLabelOr: 'ଜମା ରାଶି',
      youPayDisplay: formatInr(principal),
      youGetLabelEn: 'Annual Interest',
      youGetLabelOr: 'ବାର୍ଷିକ ସୁଧ',
      youGetDisplay: '${formatInr(annualInterestPayout.round())}/yr',
      gainLabelEn: 'Total Interest ($tenureYears yrs)',
      gainLabelOr: 'ମୋଟ ସୁଧ ($tenureYears ବର୍ଷ)',
      gainDisplay: '+${formatInr(totalInterest.round())}',
      tenureDisplayEn: '$tenureYears Year${tenureYears > 1 ? 's' : ''}',
      tenureDisplayOr: '$tenureYears ବର୍ଷ',
      breakdownRows: [
        BreakdownRow(
          labelEn: 'Principal Deposited',
          labelOr: 'ଜମା ମୂଳଧନ',
          value: formatInr(principal),
        ),
        BreakdownRow(
          labelEn: 'Annual Interest (Quarterly Compounded)',
          labelOr: 'ବାର୍ଷିକ ସୁଧ (ତ୍ରୈମାସିକ ଚକ୍ରବୃଦ୍ଧି)',
          value: formatInr(annualInterestPayout.round()),
          isHighlighted: true,
        ),
        BreakdownRow(
          labelEn: 'Total Interest ($tenureYears yrs)',
          labelOr: 'ମୋଟ ସୁଧ ($tenureYears ବର୍ଷ)',
          value: formatInr(totalInterest.round()),
        ),
        BreakdownRow(
          labelEn: 'Principal + Total Interest',
          labelOr: 'ମୂଳଧନ + ମୋଟ ସୁଧ',
          value: formatInr(totalReturn.round()),
        ),
      ],
      notesEn: const ['Interest is compounded quarterly and paid out annually.'],
      notesOr: const ['ସୁଧ ପ୍ରତି ତିନି ମାସରେ ଗଣନା ହୋଇ ବାର୍ଷିକ ପ୍ରଦାନ କରାଯାଏ।'],
    );
  }
}

class MisScssResult {
  const MisScssResult({
    required this.isScss,
    required this.principal,
    required this.interestRate,
    required this.periodicPayout,
    required this.annualInterest,
    required this.totalInterest5Years,
    required this.totalReturn,
    this.warningsEn = const [],
    this.warningsOr = const [],
  });

  final bool isScss;
  final double principal;
  final double interestRate;
  final double periodicPayout;
  final double annualInterest;
  final double totalInterest5Years;
  final double totalReturn;
  final List<String> warningsEn;
  final List<String> warningsOr;

  CalculationSummary toSummary() {
    final periodUnitEn = isScss ? 'quarter' : 'month';
    final periodUnitOr = isScss ? 'ତ୍ରୈମାସିକ' : 'ମାସିକ';
    return CalculationSummary(
      titleEn: isScss ? 'Senior Citizens Savings (SCSS)' : 'Monthly Income Scheme (MIS)',
      titleOr: isScss ? 'ବରିଷ୍ଠ ନାଗରିକ ସଞ୍ଚୟ ଯୋଜନା (SCSS)' : 'ମାସିକ ଆୟ ଯୋଜନା (MIS)',
      subtitleEn: 'Deposit ${formatInr(principal)} • 5-Year Tenure',
      subtitleOr: 'ଜମା ${formatInr(principal)} • ୫ ବର୍ଷ ଅବଧି',
      rateBadge: '${interestRate.toStringAsFixed(1)}% p.a.',
      youPayLabelEn: 'One-time Deposit',
      youPayLabelOr: 'ମୂଳ ଜମା',
      youPayDisplay: formatInr(principal),
      youGetLabelEn: isScss ? 'Quarterly Income' : 'Monthly Income',
      youGetLabelOr: isScss ? 'ତ୍ରୈମାସିକ ଆୟ' : 'ମାସିକ ଆୟ',
      youGetDisplay: '${formatInr(periodicPayout.round())}/$periodUnitEn',
      gainLabelEn: '5-Yr Total Interest',
      gainLabelOr: '୫ ବର୍ଷ ମୋଟ ସୁଧ',
      gainDisplay: '+${formatInr(totalInterest5Years.round())}',
      tenureDisplayEn: '5 Years',
      tenureDisplayOr: '୫ ବର୍ଷ',
      breakdownRows: [
        BreakdownRow(
          labelEn: 'Principal Deposited',
          labelOr: 'ମୂଳ ଜମା',
          value: formatInr(principal),
        ),
        BreakdownRow(
          labelEn: '$periodUnitOr Payout (${isScss ? '20 quarters' : '60 months'})',
          labelOr: '$periodUnitOr ପ୍ରାପ୍ତି',
          value: formatInr(periodicPayout, decimals: 2),
          isHighlighted: true,
        ),
        BreakdownRow(
          labelEn: 'Annual Interest',
          labelOr: 'ବାର୍ଷିକ ସୁଧ',
          value: formatInr(annualInterest.round()),
        ),
        BreakdownRow(
          labelEn: 'Total Interest (5 Years)',
          labelOr: 'ମୋଟ ସୁଧ (୫ ବର୍ଷ)',
          value: formatInr(totalInterest5Years.round()),
        ),
        BreakdownRow(
          labelEn: 'Principal Returned + Total Interest',
          labelOr: 'ଫେରସ୍ତ ମୂଳଧନ + ମୋଟ ସୁଧ',
          value: formatInr(totalReturn.round()),
        ),
      ],
      notesEn: warningsEn,
      notesOr: warningsOr,
    );
  }
}

class NscResult {
  const NscResult({
    required this.principal,
    required this.interestRate,
    required this.maturityValue,
    required this.totalInterest,
    required this.yearlyRows,
  });

  final double principal;
  final double interestRate;
  final double maturityValue;
  final double totalInterest;
  final List<YearlyBreakdownRow> yearlyRows;

  CalculationSummary toSummary() {
    return CalculationSummary(
      titleEn: 'National Savings Certificate (NSC VIII)',
      titleOr: 'ଜାତୀୟ ସଞ୍ଚୟ ପ୍ରମାଣପତ୍ର (NSC)',
      subtitleEn: '5-Year Lock-in • Annual Compounding',
      subtitleOr: '୫-ବର୍ଷୀୟ • ବାର୍ଷିକ ଚକ୍ରବୃଦ୍ଧି',
      rateBadge: '${interestRate.toStringAsFixed(1)}% p.a.',
      youPayLabelEn: 'Investment',
      youPayLabelOr: 'ଜମା ରାଶି',
      youPayDisplay: formatInr(principal),
      youGetLabelEn: 'Maturity (5 yrs)',
      youGetLabelOr: 'ପରିପକ୍ୱତା (୫ ବର୍ଷ)',
      youGetDisplay: formatInr(maturityValue.round()),
      gainLabelEn: 'Total Interest',
      gainLabelOr: 'ମୋଟ ସୁଧ',
      gainDisplay: '+${formatInr(totalInterest.round())}',
      tenureDisplayEn: '5 Years',
      tenureDisplayOr: '୫ ବର୍ଷ',
      breakdownRows: [
        BreakdownRow(labelEn: 'Principal', labelOr: 'ମୂଳଧନ', value: formatInr(principal)),
        BreakdownRow(
          labelEn: 'Total Accrued Interest',
          labelOr: 'ମୋଟ ସୁଧ',
          value: formatInr(totalInterest.round()),
        ),
        BreakdownRow(
          labelEn: 'Maturity Value',
          labelOr: 'ପରିପକ୍ୱତା ରାଶି',
          value: formatInr(maturityValue.round()),
          isHighlighted: true,
        ),
      ],
      scheduleHeadersEn: const ['Year', 'Opening', 'Interest', 'Closing'],
      scheduleHeadersOr: const ['ବର୍ଷ', 'ପ୍ରାରମ୍ଭିକ', 'ସୁଧ', 'ଶେଷ ରାଶି'],
      scheduleRows: yearlyRows
          .map(
            (r) => [
              'Yr ${r.year}',
              formatInr(r.openingBalance.round()),
              formatInr(r.interest.round()),
              formatInr(r.closingBalance.round()),
            ],
          )
          .toList(),
      notesEn: const ['Years 1-4 accrued interest is eligible for Section 80C reinvestment deduction.'],
      notesOr: const ['ପ୍ରଥମ ୪ ବର୍ଷର ସୁଧ ଧାରା 80C ଅଧୀନରେ ଟିକସ ଛାଡ଼ ଯୋଗ୍ୟ।'],
    );
  }
}

class KvpResult {
  const KvpResult({
    required this.principal,
    required this.interestRate,
    required this.doublingMonths,
    required this.maturityValue,
    required this.interestEarned,
  });

  final double principal;
  final double interestRate;
  final int doublingMonths;
  final double maturityValue;
  final double interestEarned;

  int get years => doublingMonths ~/ 12;
  int get remainingMonths => doublingMonths % 12;

  CalculationSummary toSummary() {
    final periodEn = '$doublingMonths months ($years yrs $remainingMonths mos)';
    final periodOr = '$doublingMonths ମାସ ($years ବର୍ଷ $remainingMonths ମାସ)';
    return CalculationSummary(
      titleEn: 'Kisan Vikas Patra (KVP)',
      titleOr: 'କିଷାନ ବିକାଶ ପତ୍ର (KVP)',
      subtitleEn: 'Doubles in $periodEn',
      subtitleOr: '$periodOr ରେ ଦୁଇଗୁଣ',
      rateBadge: '${interestRate.toStringAsFixed(1)}% p.a.',
      youPayLabelEn: 'Deposit',
      youPayLabelOr: 'ଜମା ରାଶି',
      youPayDisplay: formatInr(principal),
      youGetLabelEn: 'Maturity (2x)',
      youGetLabelOr: 'ପରିପକ୍ୱତା (୨ ଗୁଣ)',
      youGetDisplay: formatInr(maturityValue.round()),
      gainLabelEn: 'Interest Earned',
      gainLabelOr: 'ମୋଟ ସୁଧ',
      gainDisplay: '+${formatInr(interestEarned.round())}',
      tenureDisplayEn: periodEn,
      tenureDisplayOr: periodOr,
      breakdownRows: [
        BreakdownRow(labelEn: 'Principal', labelOr: 'ମୂଳଧନ', value: formatInr(principal)),
        BreakdownRow(labelEn: 'Doubling Period', labelOr: 'ଦୁଇଗୁଣ ଅବଧି', value: periodEn),
        BreakdownRow(
          labelEn: 'Maturity Amount (2x)',
          labelOr: 'ପରିପକ୍ୱତା ରାଶି (୨x)',
          value: formatInr(maturityValue.round()),
          isHighlighted: true,
        ),
      ],
      notesEn: const ['Amount doubles at maturity based on Ministry of Finance KVP schedule.'],
      notesOr: const ['ଅର୍ଥ ମନ୍ତ୍ରଣାଳୟ କେଭିପି ସୂଚୀ ଅନୁଯାୟୀ ରାଶି ଦୁଇଗୁଣ ହୁଏ।'],
    );
  }
}

class SbResult {
  const SbResult({
    required this.averageBalance,
    required this.months,
    required this.interestRate,
    required this.interestEarned,
    required this.closingBalance,
  });

  final double averageBalance;
  final int months;
  final double interestRate;
  final double interestEarned;
  final double closingBalance;

  CalculationSummary toSummary() {
    return CalculationSummary(
      titleEn: 'Post Office Savings Account (SB)',
      titleOr: 'ଡାକଘର ସଞ୍ଚୟ ଖାତା (SB)',
      subtitleEn: 'Simple interest estimator ($months months)',
      subtitleOr: 'ସରଳ ସୁଧ ହିସାବ ($months ମାସ)',
      rateBadge: '${interestRate.toStringAsFixed(1)}% p.a.',
      youPayLabelEn: 'Avg. Balance',
      youPayLabelOr: 'ହାରାହାରି ଜମା',
      youPayDisplay: formatInr(averageBalance),
      youGetLabelEn: 'Closing Balance',
      youGetLabelOr: 'ମୋଟ ରାଶି',
      youGetDisplay: formatInr(closingBalance.round()),
      gainLabelEn: 'Interest ($months mos)',
      gainLabelOr: 'ସୁଧ ($months ମାସ)',
      gainDisplay: '+${formatInr(interestEarned, decimals: 2)}',
      tenureDisplayEn: '$months Months',
      tenureDisplayOr: '$months ମାସ',
      breakdownRows: [
        BreakdownRow(labelEn: 'Average Balance', labelOr: 'ହାରାହାରି ଜମା', value: formatInr(averageBalance)),
        BreakdownRow(
          labelEn: 'Estimated Simple Interest',
          labelOr: 'ଅନୁମାନିତ ସରଳ ସୁଧ',
          value: formatInr(interestEarned, decimals: 2),
          isHighlighted: true,
        ),
        BreakdownRow(
          labelEn: 'Projected Balance',
          labelOr: 'ଆନୁମାନିକ ଶେଷ ରାଶି',
          value: formatInr(closingBalance, decimals: 2),
        ),
      ],
      notesEn: const ['Calculated on minimum balance between 10th and end of each month; credited annually.'],
      notesOr: const ['ପ୍ରତି ମାସ ୧୦ ତାରିଖରୁ ଶେଷ ପର୍ଯ୍ୟନ୍ତ ସର୍ବନିମ୍ନ ଜମା ଉପରେ ବାର୍ଷିକ ସୁଧ ଦିଆଯାଏ।'],
    );
  }
}

/// Official Department of Posts calculation engine for Small Savings Schemes.
class SmallSavingsCalculator {
  const SmallSavingsCalculator(this.rates);

  final SmallSavingsRates rates;

  /// Calculates 5-Yr RD maturity (quarterly compounding), advance deposit rebate, and default fee.
  RdResult calculateRd({
    required double monthlyDeposit,
    int months = 60,
    int advanceMonths = 0,
    int defaultMonths = 0,
  }) {
    if (monthlyDeposit <= 0 || months <= 0) {
      throw ArgumentError('Deposit and months must be positive.');
    }
    final r = rates.rdRate;
    final i = r / 400.0;
    final double maturity;
    if (months % 3 == 0) {
      final quarters = months / 3.0;
      maturity = monthlyDeposit * ((math.pow(1 + i, quarters) - 1) / (1 - math.pow(1 + i, -1 / 3)));
    } else {
      double sum = 0;
      for (int rem = months; rem >= 1; rem--) {
        final q = rem ~/ 3;
        final extraMonths = rem % 3;
        sum += monthlyDeposit * math.pow(1 + i, q) * (1 + (r / 1200.0) * extraMonths);
      }
      maturity = sum;
    }

    final totalDeposited = monthlyDeposit * months;
    final interestEarned = maturity - totalDeposited;

    double rebatePer100 = 0;
    if (advanceMonths >= 6) {
      final fullYears = advanceMonths ~/ 12;
      final remMonths = advanceMonths % 12;
      rebatePer100 = fullYears * rates.rdRebate12Per100 +
          (remMonths >= 6 ? rates.rdRebate6To11Per100 : 0.0);
    }
    final advanceRebate = rebatePer100 * (monthlyDeposit / 100.0);
    final defaultFee = defaultMonths * rates.rdDefaultFeePer100PerMonth * (monthlyDeposit / 100.0);
    final grossAdvance = advanceMonths > 0 ? monthlyDeposit * advanceMonths : 0.0;
    final netAdvance = math.max(0.0, grossAdvance - advanceRebate);

    return RdResult(
      monthlyDeposit: monthlyDeposit,
      months: months,
      interestRate: r,
      totalDeposited: totalDeposited,
      interestEarned: interestEarned,
      maturityValue: maturity,
      advanceMonths: advanceMonths,
      advanceRebate: advanceRebate,
      defaultMonths: defaultMonths,
      defaultFee: defaultFee,
      isDiscontinuedRisk: defaultMonths > rates.rdMaxDefaultsAllowed,
      netImmediatePayable: netAdvance,
    );
  }

  /// Calculates SSA (15-yr deposits, 21-yr maturity) with yearly breakdown.
  SsaPpfResult calculateSsa({
    required double depositAmount,
    bool isMonthly = false,
  }) {
    final annualTotal = isMonthly ? depositAmount * 12 : depositAmount;
    final warningsEn = <String>[
      'Deposits apply for Years 1-15; corpus compounds through Year 21.',
    ];
    final warningsOr = <String>[
      'ପ୍ରଥମ ୧୫ ବର୍ଷ ଜମା ଏବଂ ୨୧ ବର୍ଷରେ ପରିପକ୍ୱତା।',
    ];
    if (annualTotal < 250 || annualTotal > 150000) {
      warningsEn.add('Official SSA annual limit is ₹250 to ₹1,50,000.');
      warningsOr.add('ସରକାରୀ ସୀମା: ବାର୍ଷିକ ₹୨୫୦ ରୁ ₹୧,୫୦,୦୦୦।');
    }
    return _simulateAnnualCompoundedScheme(
      isSsa: true,
      depositInput: depositAmount,
      isMonthly: isMonthly,
      rate: rates.ssaRate,
      depositYears: rates.ssaDepositYears,
      maturityYears: rates.ssaMaturityYears,
      warningsEn: warningsEn,
      warningsOr: warningsOr,
    );
  }

  /// Calculates PPF (15-yr annual compounding) with yearly breakdown.
  SsaPpfResult calculatePpf({
    required double depositAmount,
    bool isMonthly = false,
    int tenureYears = 15,
  }) {
    final annualTotal = isMonthly ? depositAmount * 12 : depositAmount;
    final warningsEn = <String>[
      'Interest is calculated on lowest balance between 5th and end of month.',
    ];
    final warningsOr = <String>[
      'ପ୍ରତି ମାସ ୫ ତାରିଖରୁ ଶେଷ ପର୍ଯ୍ୟନ୍ତ ସର୍ବନିମ୍ନ ଜମା ଉପରେ ସୁଧ ହିସାବ ହୁଏ।',
    ];
    if (annualTotal < 500 || annualTotal > 150000) {
      warningsEn.add('Official PPF annual limit is ₹500 to ₹1,50,000.');
      warningsOr.add('ସରକାରୀ ସୀମା: ବାର୍ଷିକ ₹୫୦୦ ରୁ ₹୧,୫୦,୦୦୦।');
    }
    return _simulateAnnualCompoundedScheme(
      isSsa: false,
      depositInput: depositAmount,
      isMonthly: isMonthly,
      rate: rates.ppfRate,
      depositYears: tenureYears,
      maturityYears: tenureYears,
      warningsEn: warningsEn,
      warningsOr: warningsOr,
    );
  }

  SsaPpfResult _simulateAnnualCompoundedScheme({
    required bool isSsa,
    required double depositInput,
    required bool isMonthly,
    required double rate,
    required int depositYears,
    required int maturityYears,
    required List<String> warningsEn,
    required List<String> warningsOr,
  }) {
    double balance = 0.0;
    double totalDeposited = 0.0;
    double totalInterest = 0.0;
    final rows = <YearlyBreakdownRow>[];

    for (int yr = 1; yr <= maturityYears; yr++) {
      final opening = balance;
      final isDepositYear = yr <= depositYears;
      final yearDeposit = isDepositYear ? (isMonthly ? depositInput * 12 : depositInput) : 0.0;
      final double interest;
      if (!isDepositYear) {
        interest = opening * (rate / 100.0);
      } else if (isMonthly) {
        // Monthly deposits credited on/before 5th earn 12, 11, ..., 1 months => avg 6.5 months.
        interest = (opening + 6.5 * depositInput) * (rate / 100.0);
      } else {
        // Annual lump-sum deposited on/before April 5 earns full 12 months interest.
        interest = (opening + yearDeposit) * (rate / 100.0);
      }
      balance = opening + yearDeposit + interest;
      totalDeposited += yearDeposit;
      totalInterest += interest;
      rows.add(
        YearlyBreakdownRow(
          year: yr,
          openingBalance: opening,
          deposit: yearDeposit,
          interest: interest,
          closingBalance: balance,
        ),
      );
    }

    return SsaPpfResult(
      isSsa: isSsa,
      depositInput: depositInput,
      isMonthlyDeposit: isMonthly,
      interestRate: rate,
      depositYears: depositYears,
      maturityYears: maturityYears,
      totalDeposited: totalDeposited,
      totalInterest: totalInterest,
      maturityValue: balance,
      yearlyBreakdown: rows,
      warningsEn: warningsEn,
      warningsOr: warningsOr,
    );
  }

  /// Calculates Time Deposit (1, 2, 3, or 5-Yr) annual interest payout with quarterly compounding.
  TdResult calculateTd({
    required double principal,
    required int tenureYears,
  }) {
    final r = rates.tdRateForYears(tenureYears);
    final effectiveAnnualFactor = math.pow(1 + r / 400.0, 4) - 1;
    final annualInterest = principal * effectiveAnnualFactor;
    final totalInterest = annualInterest * tenureYears;
    return TdResult(
      principal: principal,
      tenureYears: tenureYears,
      interestRate: r,
      annualInterestPayout: annualInterest,
      totalInterest: totalInterest,
      totalReturn: principal + totalInterest,
    );
  }

  /// Calculates Monthly Income Scheme (MIS) monthly interest payout.
  MisScssResult calculateMis({
    required double principal,
    bool isJoint = false,
  }) {
    final r = rates.misRate;
    final monthly = principal * (r / 1200.0);
    final annual = monthly * 12;
    final totalInterest = monthly * 60;
    final maxLimit = isJoint ? 1500000.0 : 900000.0;
    final warningsEn = <String>[
      'Interest is paid monthly; principal returned after 5 years.',
    ];
    final warningsOr = <String>[
      'ପ୍ରତି ମାସ ସୁଧ ମିଳେ; ୫ ବର୍ଷ ପରେ ମୂଳଧନ ଫେରସ୍ତ।',
    ];
    if (principal > maxLimit) {
      warningsEn.add('Exceeds official MIS limit (${formatInr(maxLimit)}).');
      warningsOr.add('ସରକାରୀ MIS ସୀମା (${formatInr(maxLimit)}) ଠାରୁ ଅଧିକ।');
    }
    return MisScssResult(
      isScss: false,
      principal: principal,
      interestRate: r,
      periodicPayout: monthly,
      annualInterest: annual,
      totalInterest5Years: totalInterest,
      totalReturn: principal + totalInterest,
      warningsEn: warningsEn,
      warningsOr: warningsOr,
    );
  }

  /// Calculates Senior Citizens Savings Scheme (SCSS) quarterly interest payout.
  MisScssResult calculateScss({
    required double principal,
  }) {
    final r = rates.scssRate;
    final quarterly = principal * (r / 400.0);
    final annual = quarterly * 4;
    final totalInterest = quarterly * 20;
    final warningsEn = <String>[
      'Interest is paid quarterly; eligible for age 60+ (or 55+ retired).',
    ];
    final warningsOr = <String>[
      'ପ୍ରତି ତିନି ମାସରେ ସୁଧ ମିଳେ; ୬୦+ ବର୍ଷ ନାଗରିକଙ୍କ ପାଇଁ।',
    ];
    if (principal > 3000000) {
      warningsEn.add('Exceeds official SCSS maximum deposit limit (₹30,00,000).');
      warningsOr.add('ସରକାରୀ SCSS ସୀମା (₹୩୦,୦୦,୦୦୦) ଠାରୁ ଅଧିକ।');
    }
    return MisScssResult(
      isScss: true,
      principal: principal,
      interestRate: r,
      periodicPayout: quarterly,
      annualInterest: annual,
      totalInterest5Years: totalInterest,
      totalReturn: principal + totalInterest,
      warningsEn: warningsEn,
      warningsOr: warningsOr,
    );
  }

  /// Calculates 5-Year NSC (VIII Issue) maturity with annual compounding.
  NscResult calculateNsc({required double principal}) {
    final r = rates.nscRate;
    double balance = principal;
    final rows = <YearlyBreakdownRow>[];
    for (int yr = 1; yr <= 5; yr++) {
      final opening = balance;
      final interest = opening * (r / 100.0);
      balance = opening + interest;
      rows.add(
        YearlyBreakdownRow(
          year: yr,
          openingBalance: opening,
          deposit: yr == 1 ? principal : 0.0,
          interest: interest,
          closingBalance: balance,
        ),
      );
    }
    return NscResult(
      principal: principal,
      interestRate: r,
      maturityValue: balance,
      totalInterest: balance - principal,
      yearlyRows: rows,
    );
  }

  /// Calculates Kisan Vikas Patra (KVP) doubling period and maturity value.
  KvpResult calculateKvp({required double principal}) {
    return KvpResult(
      principal: principal,
      interestRate: rates.kvpRate,
      doublingMonths: rates.kvpDoublingMonths,
      maturityValue: principal * 2,
      interestEarned: principal,
    );
  }

  /// Calculates Post Office Savings Account (SB) simple interest estimate.
  SbResult calculateSb({
    required double averageBalance,
    int months = 12,
  }) {
    final r = rates.sbRate;
    final interest = averageBalance * (r / 100.0) * (months / 12.0);
    return SbResult(
      averageBalance: averageBalance,
      months: months,
      interestRate: r,
      interestEarned: interest,
      closingBalance: averageBalance + interest,
    );
  }
}
