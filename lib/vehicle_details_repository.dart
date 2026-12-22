import 'models.dart';
import 'models/vehicle_management.dart';
import 'services/vehicle_management_api.dart';

/// مستودع تفاصيل المركبة (اسم المركبة + رقم الهيكل VIN).
///
/// لا يوجد تخزين محلي: التسجيل يُرسَل إلى `POST /api/vehicles/` ويُحفظ
/// في قاعدة بيانات الباك إند، والبحث يُرسَل إلى
/// `GET /api/vehicles/search/` برقم الهيكل أو اسم المركبة.
class VehicleDetailsRepository {
  VehicleDetailsRepository({VehicleManagementApi? api})
      : _api = api ?? HttpVehicleManagementApi();

  final VehicleManagementApi _api;

  /// تسجيل مركبة جديدة في الباك إند وإرجاع سجلها بعد حفظه.
  Future<VehicleDetailsRecord> register({
    required String name,
    required String vin,
    required String vinSource,
    String? make,
    String? model,
    int? year,
  }) async {
    final vehicle = await _api.registerVehicle(
      vin: vin,
      vehicleName: name,
      make: make,
      model: model,
      year: year,
    );

    return VehicleDetailsRecord(
      id: vehicle.id,
      name: vehicle.vehicleName,
      vin: vehicle.vin,
      vinSource: vinSource,
      createdAt: vehicle.createdAt,
      make: vehicle.make ?? make,
      model: vehicle.model ?? model,
      year: vehicle.year ?? year,
    );
  }

  /// البحث عن مركبات مسجّلة برقم الهيكل أو اسم المركبة.
  ///
  /// رقم الهيكل الكامل يُرسَل في `vin` (مطابقة دقيقة غير حساسة لحالة
  /// الأحرف)، وأي استعلام آخر يُرسَل في `search` (مطابقة جزئية للاسم
  /// أو رقم الهيكل).
  Future<PagedResult<Vehicle>> search(String query) {
    final trimmed = query.trim();
    final normalizedVin = VehicleVin.normalize(trimmed);
    final searchQuery = VehicleVin.isValid(normalizedVin)
        ? VehicleSearchQuery(vin: normalizedVin)
        : VehicleSearchQuery(search: trimmed);
    return _api.searchVehicles(searchQuery);
  }

  /// إرسال المواصفات الموسّعة إلى الخادم (`PUT /api/vehicles/:id/specs/`).
  ///
  /// ترمي [VehicleApiException]؛ برمز 501 إن لم يدعم العميل المزامنة بعد
  /// (يعامله صندوق الإرسال كنقطة نهاية غير منشورة فيؤجل ولا يحذف).
  Future<void> pushSpecs(String vehicleId, Map<String, dynamic> specs) async {
    final api = _api;
    if (api is! VehicleSpecsRemote) {
      throw const VehicleApiException(
        'مزامنة مواصفات المركبة غير مدعومة بعد.',
        statusCode: 501,
      );
    }
    final id = vehicleId.startsWith('vehicle:')
        ? vehicleId.substring(8)
        : vehicleId;
    await (api as VehicleSpecsRemote).updateVehicleSpecs(id, specs);
  }

  VehicleDeletionRemote get _deletion {
    final api = _api;
    if (api is VehicleDeletionRemote) return api as VehicleDeletionRemote;
    throw const VehicleApiException('حذف المركبات غير مدعوم بعد.',
        statusCode: 501);
  }

  /// حذف المركبة وسجلاتها من الخادم نهائياً. ترمي [VehicleApiException].
  Future<void> delete(String vehicleId) =>
      _deletion.deleteVehicle(vehicleId.replaceFirst('vehicle:', '').trim());

  /// مركبات الحساب نفسه، الأحدث أولاً، دون كلمة بحث.
  Future<PagedResult<Vehicle>> owned({int offset = 0, int limit = 50}) =>
      _deletion.ownedVehicles(offset: offset, limit: limit);

  /// إغلاق موارد HTTP عند انتهاء استخدام المستودع.
  void dispose() {
    final api = _api;
    if (api is HttpVehicleManagementApi) api.close();
  }
}
