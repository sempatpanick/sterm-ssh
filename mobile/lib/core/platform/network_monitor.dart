import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final networkChangesProvider = StreamProvider<bool>(
  (ref) => Connectivity().onConnectivityChanged.map(
    (networks) => networks.any((network) => network != ConnectivityResult.none),
  ),
);
