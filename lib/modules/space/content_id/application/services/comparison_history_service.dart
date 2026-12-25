import 'dart:convert';
import 'dart:math';
import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Persists completed comparison outcomes independently from media metadata.
/// Each entry records the algorithm/version so historical scores retain context.
class ComparisonHistoryService {
  ComparisonHistoryService({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider ?? (() => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;
  Future<Database> get _db => _databaseProvider();
  String _id(String prefix) => '$prefix${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(99999)}';
  String _now() => DateTime.now().toUtc().toIso8601String();

  Future<void> saveComparison({required String leftId,required String rightId,required double score,required int matches,required int offsetMs,required String algorithm,required String version,Map<String,Object?>? result}) async {
    await (await _db).insert('comparison_histories',{'id':_id('cmp'),'left_media_id':leftId,'right_media_id':rightId,'match_score':score,'matched_landmarks':matches,'offset_ms':offsetMs,'algorithm_key':algorithm,'algorithm_version':version,'result_json':result==null?null:jsonEncode(result),'created_at':_now()});
  }

  Future<List<Map<String,Object?>>> comparisonHistory() async => (await _db).rawQuery('SELECT c.*, l.original_name left_name, r.original_name right_name FROM comparison_histories c JOIN media_files l ON l.id=c.left_media_id JOIN media_files r ON r.id=c.right_media_id ORDER BY c.created_at DESC');
}
