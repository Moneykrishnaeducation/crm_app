import Foundation
import LocalAuthentication
import Security

final class BiometricSecureKey {
  private let tag = "com.vtindex.crm.biometric.signing.v1".data(using: .utf8)!

  func createKey() throws -> String {
    deleteKey()
    var accessError: Unmanaged<CFError>?
    guard let access = SecAccessControlCreateWithFlags(
      nil,
      kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
      [.privateKeyUsage, .biometryCurrentSet],
      &accessError
    ) else {
      throw accessError!.takeRetainedValue() as Error
    }

    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeySizeInBits as String: 256,
      kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
      kSecPrivateKeyAttrs as String: [
        kSecAttrIsPermanent as String: true,
        kSecAttrApplicationTag as String: tag,
        kSecAttrAccessControl as String: access
      ]
    ]

    var createError: Unmanaged<CFError>?
    guard let privateKey = SecKeyCreateRandomKey(attributes as CFDictionary, &createError) else {
      throw createError!.takeRetainedValue() as Error
    }
    guard let publicKey = SecKeyCopyPublicKey(privateKey),
          let raw = SecKeyCopyExternalRepresentation(publicKey, nil) as Data? else {
      throw NSError(domain: "VTIndexBiometric", code: 1, userInfo: [
        NSLocalizedDescriptionKey: "Could not export the biometric public key."
      ])
    }

    // ANSI X9.63 uncompressed P-256 point wrapped as SubjectPublicKeyInfo.
    let prefix = Data([0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2A, 0x86, 0x48,
                       0xCE, 0x3D, 0x02, 0x01, 0x06, 0x08, 0x2A, 0x86, 0x48,
                       0xCE, 0x3D, 0x03, 0x01, 0x07, 0x03, 0x42, 0x00])
    return prefix.appending(raw).base64EncodedString()
  }

  func sign(message: String, reason: String, completion: @escaping (Result<String, Error>) -> Void) {
    let context = LAContext()
    context.localizedFallbackTitle = ""
    context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                           localizedReason: reason) { [weak self] success, authError in
      guard let self = self else { return }
      guard success else {
        completion(.failure(authError ?? NSError(domain: "VTIndexBiometric", code: 2)))
        return
      }

      let query: [String: Any] = [
        kSecClass as String: kSecClassKey,
        kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
        kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
        kSecAttrApplicationTag as String: self.tag,
        kSecReturnRef as String: true,
        kSecUseAuthenticationContext as String: context
      ]
      var item: CFTypeRef?
      let status = SecItemCopyMatching(query as CFDictionary, &item)
      guard status == errSecSuccess, let privateKey = item as! SecKey? else {
        completion(.failure(NSError(domain: "VTIndexBiometric", code: Int(status), userInfo: [
          NSLocalizedDescriptionKey: "The Secure Enclave signing key is unavailable."
        ])))
        return
      }

      let data = Data(message.utf8)
      var signError: Unmanaged<CFError>?
      guard let signature = SecKeyCreateSignature(
        privateKey,
        .ecdsaSignatureMessageX962SHA256,
        data as CFData,
        &signError
      ) as Data? else {
        completion(.failure(signError!.takeRetainedValue() as Error))
        return
      }
      completion(.success(signature.base64EncodedString()))
    }
  }

  func isKeyAvailable() -> Bool {
    let query: [String: Any] = [
      kSecClass as String: kSecClassKey,
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
      kSecAttrApplicationTag as String: tag,
      kSecReturnAttributes as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne
    ]
    var item: CFTypeRef?
    return SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess
  }

  func deleteKey() {
    let query: [String: Any] = [
      kSecClass as String: kSecClassKey,
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrApplicationTag as String: tag
    ]
    SecItemDelete(query as CFDictionary)
  }
}
