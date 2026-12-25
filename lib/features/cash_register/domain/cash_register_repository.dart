import 'entities.dart';

abstract class CashRegisterRepository {
  Stream<CashSession?> watchOpenSession(String shopId);
  Stream<List<CashSession>> watchSessions(String shopId);

  /// Ouvre une session de caisse avec le fond de caisse initial.
  Future<CashSession> openSession({
    required String shopId,
    required int openingAmount,
    String? userId,
  });

  /// Clôture la session : compare l'espèce comptée à l'espèce attendue.
  Future<CashSession> closeSession({
    required String sessionId,
    required int countedAmount,
    String? note,
  });

  /// Mouvements d'espèces entre deux dates (bornes incluses).
  Future<CashFlow> getCashFlow(String shopId, {required DateTime from, required DateTime to});

  /// Solde de caisse global (tous mouvements confondus).
  Future<int> getGlobalBalance(String shopId);

  /// Espèce attendue dans la session à l'instant [asOf].
  Future<int> expectedInSession(CashSession session, {DateTime? asOf});
}
