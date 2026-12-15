const _ones = [
  '', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', //
  'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen',
];
const _tens = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];

String _below100(int n) => n < 20 ? _ones[n] : [_tens[n ~/ 10], if (n % 10 > 0) _ones[n % 10]].join(' ');

String _below1000(int n) => [
      if (n >= 100) '${_ones[n ~/ 100]} Hundred',
      if (n % 100 > 0) _below100(n % 100),
    ].join(' ');

/// A whole number in words using lakh and crore, as written on bills in Pakistan.
String numberInWords(int n) {
  if (n == 0) return 'Zero';
  final parts = <String>[];
  final crore = n ~/ 10000000;
  n %= 10000000;
  if (crore > 0) parts.add('${numberInWords(crore)} Crore');
  final lakh = n ~/ 100000;
  n %= 100000;
  if (lakh > 0) parts.add('${_below100(lakh)} Lakh');
  final thousand = n ~/ 1000;
  n %= 1000;
  if (thousand > 0) parts.add('${_below100(thousand)} Thousand');
  if (n > 0) parts.add(_below1000(n));
  return parts.join(' ');
}

/// "Rupees Two Thousand Two Hundred Seventy Only", with paisa when there are any.
String amountInWords(double amount) {
  final paisaTotal = (amount * 100).round();
  final rupees = paisaTotal ~/ 100;
  final paisa = paisaTotal % 100;
  final words = 'Rupees ${numberInWords(rupees)}';
  return paisa > 0 ? '$words and ${numberInWords(paisa)} Paisa Only' : '$words Only';
}
