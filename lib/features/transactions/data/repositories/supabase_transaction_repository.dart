import 'package:timezone/timezone.dart' as tz;
import 'package:fpdart/fpdart.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/error/failure.dart';
import '../../../billing/domain/entities/cart_item.dart';
import '../../domain/entities/sale_transaction.dart';
import '../../domain/repositories/transaction_repository.dart';

class SupabaseTransactionRepository implements TransactionRepository {
  final SupabaseClient _client;

  final String _storeId;
  final tz.Location _timeZone;

  SupabaseTransactionRepository(this._client, this._storeId, String timeZone)
      : _timeZone = tz.getLocation(timeZone);

  SaleTransactionItem _toItem(Map<String, dynamic> row) => SaleTransactionItem(
        productId: row['product_id'] as String?,
        barcode: row['barcode'] as String,
        productName: row['product_name'] as String,
        unitPrice: (row['unit_price'] as num).toDouble(),
        quantity: row['quantity'] as int,
      );

  SaleTransaction _toTransaction(Map<String, dynamic> row) {
    final items = (row['transaction_items'] as List? ?? const [])
        .map((item) => _toItem(item as Map<String, dynamic>))
        .toList();
    return SaleTransaction(
      id: row['id'] as String,
      storeId: row['store_id'] as String,
      staffId: row['staff_id'] as String,
      staffName: row['staff_name'] as String,
      completedAt: tz.TZDateTime.from(
          DateTime.parse(row['completed_at'] as String), _timeZone),
      total: (row['total'] as num).toDouble(),
      shopName: row['shop_name'] as String?,
      items: items,
    );
  }

  @override
  Future<Either<Failure, SaleTransaction>> completeCheckout({
    required String clientTransactionId,
    required List<CartItem> items,
  }) async {
    try {
      final row = await _client.rpc('store_checkout', params: {
        'p_store_id': _storeId,
        'p_client_transaction_id': clientTransactionId,
        'p_items': items
            .map((item) => {
                  'product_id': item.product.id,
                  'quantity': item.quantity,
                })
            .toList(),
      }) as Map<String, dynamic>;
      final hydrated = await _client
          .from('transactions')
          .select('*, transaction_items(*)')
          .eq('store_id', _storeId)
          .eq('id', row['id'])
          .single();
      return Right(_toTransaction(hydrated));
    } catch (error) {
      return Left(RemoteFailure(error.toString()));
    }
  }

  @override
  Future<Either<Failure, List<SaleTransaction>>> getTransactions({
    DateTime? from,
    DateTime? to,
  }) async {
    try {
      String? asDate(DateTime? date) =>
          date?.toIso8601String().split('T').first;
      final rows = await _client.rpc<List<dynamic>>('store_sales', params: {
        'p_store_id': _storeId,
        'p_from': asDate(from),
        'p_to': asDate(to),
      });
      return Right(rows
          .map((row) => _toTransaction(row as Map<String, dynamic>))
          .toList());
    } catch (error) {
      return Left(RemoteFailure(error.toString()));
    }
  }
}
