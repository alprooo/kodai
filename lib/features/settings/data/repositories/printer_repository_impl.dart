import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import '../../../../core/data/hive_database.dart';
import '../../../../core/utils/printer_helper.dart';
import '../../domain/repositories/printer_repository.dart';

class PrinterRepositoryImpl implements PrinterRepository {
  final PrinterHelper _printerHelper = PrinterHelper();
  final String storeId;

  PrinterRepositoryImpl({required this.storeId});

  String get _macKey => 'printer_mac:$storeId';
  String get _nameKey => 'printer_name:$storeId';

  @override
  Future<List<BluetoothInfo>> scanDevices() async {
    if (await _printerHelper.checkPermission()) {
      return await _printerHelper.getBondedDevices();
    }
    throw Exception('Bluetooth permission denied');
  }

  @override
  Future<bool> connect(String macAddress) async {
    return await _printerHelper.connect(macAddress);
  }

  @override
  Future<bool> disconnect() async {
    return await _printerHelper.disconnect();
  }

  @override
  String? getSavedPrinterMac() {
    return HiveDatabase.settingsBox.get(_macKey);
  }

  @override
  String? getSavedPrinterName() {
    return HiveDatabase.settingsBox.get(_nameKey);
  }

  @override
  Future<void> savePrinterData(String mac, String name) async {
    await HiveDatabase.settingsBox.put(_macKey, mac);
    await HiveDatabase.settingsBox.put(_nameKey, name);
  }

  @override
  Future<void> clearPrinterData() async {
    await HiveDatabase.settingsBox.delete(_macKey);
    await HiveDatabase.settingsBox.delete(_nameKey);
  }

  @override
  Future<void> testPrint(String shopName) async {
    final mac = getSavedPrinterMac();
    if (mac == null || !await _printerHelper.connect(mac)) {
      throw StateError('Printer toko belum terhubung.');
    }
    await _printerHelper
        .printText("Cetak Uji\n\n$shopName\n\n----------------\n\n");
  }
}
