import 'package:fpdart/fpdart.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/error/failure.dart';
import '../../domain/entities/shop.dart';
import '../../domain/repositories/shop_repository.dart';

class ShopRepositoryImpl implements ShopRepository {
  final SupabaseClient _client;
  final String _storeId;

  const ShopRepositoryImpl(this._client, this._storeId);

  @override
  Future<Either<Failure, Shop>> getShop() async {
    try {
      final row =
          await _client.from('stores').select().eq('id', _storeId).single();
      return Right(Shop(
        name: row['name'] as String,
        addressLine1: row['address_line_1'] as String,
        addressLine2: row['address_line_2'] as String,
        phoneNumber: row['phone_number'] as String,
        upiId: row['upi_id'] as String,
        footerText: row['footer_text'] as String,
      ));
    } catch (error) {
      return Left(RemoteFailure(error.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> updateShop(Shop shop) async {
    try {
      await _client
          .from('stores')
          .update({
            'name': shop.name.trim(),
            'address_line_1': shop.addressLine1,
            'address_line_2': shop.addressLine2,
            'phone_number': shop.phoneNumber,
            'upi_id': shop.upiId,
            'footer_text': shop.footerText,
          })
          .eq('id', _storeId)
          .select('id')
          .single();
      return const Right(null);
    } catch (error) {
      return Left(RemoteFailure(error.toString()));
    }
  }
}
