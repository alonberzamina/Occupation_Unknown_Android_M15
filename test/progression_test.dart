import 'package:flutter_test/flutter_test.dart';
import 'package:occupation_unknown/main.dart';

void main() {
  test('detective ranks use lifetime solved cases', () {
    expect(detectiveRankForSolved(0), 'Detective Intern');
    expect(detectiveRankForSolved(14), 'Detective Intern');
    expect(detectiveRankForSolved(15), 'Junior Detective');
    expect(detectiveRankForSolved(75), 'Detective');
    expect(detectiveRankForSolved(200), 'Senior Detective');
    expect(detectiveRankForSolved(400), 'Lead Detective');
    expect(detectiveRankForSolved(650), 'Master Detective');
    expect(detectiveRankForSolved(900), 'Chief Investigator');
    expect(detectiveRankForSolved(1500), 'Chief Investigator');
  });
}
