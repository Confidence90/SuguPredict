import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../data/remote/api_sugupredict.dart';
import '../data/remote/client_api.dart';
import '../data/session/stockage_session.dart';
import 'session.dart';

final stockageSessionProvider = Provider<StockageSession>(
  (ref) => StockageSecurise(),
);

final clientApiProvider = Provider<ClientApi>((ref) {
  final client = ClientApi(
    urlBase: apiUrl,
    stockage: ref.watch(stockageSessionProvider),
  );
  client.surSessionExpiree = (message) =>
      ref.read(sessionProvider.notifier).sessionExpiree(message);
  return client;
});

final apiProvider = Provider<ApiSugupredict>(
  (ref) => ApiSugupredict(ref.watch(clientApiProvider)),
);
