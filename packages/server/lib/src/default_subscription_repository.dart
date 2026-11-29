import 'repository/in_memory_subscription_repository.dart';
import 'repository/subscription_repository.dart';

/// [feedUrls] の各 URL を未取得状態で [repository] に冪等登録する。
/// 登録済みの URL や重複した URL は二重登録されない。
Future<void> registerSubscriptions(
  SubscriptionRepository repository,
  Iterable<String> feedUrls,
) async {
  for (final feedUrl in feedUrls) {
    await repository.add(feedUrl);
  }
}

/// 起動時に [feedUrl] を未取得状態で登録したリポジトリを返す。
/// [repository] を省略するとインメモリのリポジトリを使う。
/// 登録済みの URL は重複して登録されない。
Future<SubscriptionRepository> createDefaultSubscriptionRepository({
  SubscriptionRepository? repository,
  required String feedUrl,
}) async {
  final target = repository ?? InMemorySubscriptionRepository();
  await registerSubscriptions(target, [feedUrl]);
  return target;
}
