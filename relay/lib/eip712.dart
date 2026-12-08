import 'dart:convert';

import 'keccak.dart';

/// EIP-712's typed-data hashing, with this folder's own Keccak-256 (keccak.dart): what an Ethereum contract checks a
/// signature over when it asks for more than a message, as the Stardust bridge does for its vouchers
/// (stardust_bridge.dart, and contracts/stardust/src/StardustBridge.sol in the app). Only the pieces those need: words
/// of 32 bytes, a type's hash, a domain, and the digest `keccak256(0x19 0x01 ‖ domain ‖ struct)`. Held to the EIP's own
/// "Mail" example in test/eip712_test.dart.
class Eip712 {
  static final BigInt _two256 = BigInt.one << 256;

  /// The hash of a type's words, such as `Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)`.
  static List<int> typeHash(String type) => keccak256(utf8.encode(type));

  /// How a string or bytes go into a struct: their hash.
  static List<int> stringWord(String text) => keccak256(utf8.encode(text));

  /// A whole number from 0 to 2²⁵⁶−1 as 32 bytes, big-endian.
  static List<int> uintWord(BigInt v) {
    if (v.isNegative || v >= _two256) throw ArgumentError('$v does not fit in 256 bits');
    return [for (var i = 31; i >= 0; i--) ((v >> (8 * i)) & BigInt.from(0xff)).toInt()];
  }

  /// An address ("0x" and 40 hex digits, any case) as 32 bytes: 12 zeros, then its 20.
  static List<int> addressWord(String address) => [...List.filled(12, 0), ...addressBytes(address)];

  /// 32 bytes as they are: a bytes32.
  static List<int> bytes32Word(List<int> b) {
    if (b.length != 32) throw ArgumentError('a bytes32 is 32 bytes');
    return List.of(b);
  }

  /// The 20 bytes of an address; throws where [address] is not one.
  static List<int> addressBytes(String address) {
    final a = address.toLowerCase();
    if (!_address.hasMatch(a)) throw ArgumentError('not an address: $address');
    return unhex(a.substring(2));
  }

  static final _address = RegExp(r'^0x[0-9a-f]{40}$');

  /// Whether [text] is an address ("0x" and 40 hex digits). Its capitals are not checked: the relay keeps addresses in
  /// lower case.
  static bool isAddress(String text) => _address.hasMatch(text.toLowerCase());

  /// The domain separator of `EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)`.
  static List<int> domainSeparator({required String name, required String version, required int chainId, required String verifyingContract}) => keccak256([
    ...typeHash('EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)'),
    ...stringWord(name),
    ...stringWord(version),
    ...uintWord(BigInt.from(chainId)),
    ...addressWord(verifyingContract),
  ]);

  /// What is signed: `keccak256(0x19 0x01 ‖ domainSeparator ‖ structHash)`.
  static List<int> digest(List<int> domainSeparator, List<int> structHash) => keccak256([0x19, 0x01, ...domainSeparator, ...structHash]);

  /// Hex (with or without "0x") as bytes; throws where it is not.
  static List<int> unhex(String hex) {
    final h = hex.startsWith('0x') ? hex.substring(2) : hex;
    if (h.length.isOdd) throw FormatException('odd hex', hex);
    return [for (var i = 0; i < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)];
  }

  /// Bytes as "0x" and lower-case hex.
  static String hex0x(List<int> bytes) => '0x${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
}
