import 'package:flutter_test/flutter_test.dart';
import 'package:quax/utils/downloads.dart';

void main() {
  group('safeFileName()', () {
    test('Should keep the name of a media as it is', () {
      expect(safeFileName('DogsTrust-F1x2_ab-Cd.jpg'), 'DogsTrust-F1x2_ab-Cd.jpg',
          reason: 'A user name followed by the name of the file on X is already safe, and should stay recognizable');
    });

    test('Should not let a user name climb out of the download folder', () {
      final name = safeFileName('../../Android/media/x-photo.jpg');
      expect(name, isNot(contains('/')),
          reason: 'A slash would let a user name from an imported backup write anywhere the app can');
      expect(name, isNot(startsWith('.')), reason: 'A name made only of dots would point at the folder above');
    });

    test('Should not name a hidden file', () {
      expect(safeFileName('.nomedia'), '_nomedia',
          reason: 'A leading dot would hide the file, or hide the whole folder from the gallery');
    });
  });
}
