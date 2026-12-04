import '../../core/errors/app_error.dart';
import '../../core/models/food.dart';
import '../food/data/packaged_food_repository.dart';
import 'verified_packaged_store.dart';

/// Packaged lookup that falls back to a label the person already confirmed
/// when the network call fails.
class OfflineVerifiedPackagedRepository implements PackagedFoodRepository {
  OfflineVerifiedPackagedRepository({
    required PackagedFoodRepository remote,
    required VerifiedPackagedStore store,
  })  : _remote = remote,
        _store = store;

  final PackagedFoodRepository _remote;
  final VerifiedPackagedStore _store;

  @override
  Future<Food?> lookupBarcode(String barcode) async {
    try {
      return await _remote.lookupBarcode(barcode);
    } on NetworkError {
      final cached = _store.getByBarcode(barcode);
      if (cached != null) return cached;
      rethrow;
    }
  }
}
