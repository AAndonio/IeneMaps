String formatBytes(int b) => b < 1e6
    ? '${(b / 1e3).round()} kB'
    : b < 1e9
    ? '${(b / 1e6).round()} MB'
    : '${(b / 1e9).toStringAsFixed(1).replaceFirst('.', ',')} GB';

String formatDuration(Duration d) {
  final m = (d.inSeconds / 60).ceil();
  if (m < 60) return '$m min';
  return m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${m % 60} min';
}
