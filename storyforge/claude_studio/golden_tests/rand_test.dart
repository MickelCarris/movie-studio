import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/pyrandom.dart';
void main(){ test('py',(){ final r=PyRandom(11); print([r.random(),r.uniform(-2,3),r.randint(5,8),r.choice([2,3]),r.random()]); final q=PyRandom(3); print(q.uniform(-40,1320));});}
