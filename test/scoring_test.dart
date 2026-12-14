import 'package:flutter_test/flutter_test.dart';
import 'package:occupation_unknown/main.dart';

void main() {
  test('star rating follows information efficiency bands', () {
    expect(starRatingForEfficiency(100), 5);
    expect(starRatingForEfficiency(90), 5);
    expect(starRatingForEfficiency(89), 4);
    expect(starRatingForEfficiency(75), 4);
    expect(starRatingForEfficiency(74), 3);
    expect(starRatingForEfficiency(60), 3);
    expect(starRatingForEfficiency(59), 2);
    expect(starRatingForEfficiency(40), 2);
    expect(starRatingForEfficiency(39), 1);
    expect(starRatingForEfficiency(1), 1);
    expect(starRatingForEfficiency(0), 0);
  });

  test('star text renders five positions', () {
    expect(starText(5), '★★★★★');
    expect(starText(4), '★★★★☆');
    expect(starText(0), '☆☆☆☆☆');
  });
}
