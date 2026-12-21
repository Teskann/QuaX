import 'dart:math';

/// Draws delays of [floor] plus a log-normal extra, capped at [cap].
class RandomDelay {
  final Duration floor;
  final Duration median;
  final double sigma;
  final Duration? cap;

  const RandomDelay({required this.floor, required this.median, this.sigma = 0.86, this.cap});

  static const none = RandomDelay(floor: Duration.zero, median: Duration.zero);

  Duration draw(Random random) {
    final delay = floor + median * exp(sigma * _standardNormal(random));
    final cap = this.cap;
    return cap != null && delay > cap ? cap : delay;
  }
}

/// Draws from a normal law, with the Box-Muller transform.
double _standardNormal(Random random) => sqrt(-2 * log(1 - random.nextDouble())) * cos(2 * pi * random.nextDouble());
