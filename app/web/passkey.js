// Coach212 : passkeys (empreinte / visage) pour la connexion sur le site web.
// Les options arrivent en JSON (format WebAuthn « JSON »), la réponse repart en JSON.
(function () {
  const toBuf = (s) => {
    const b64 = s.replace(/-/g, '+').replace(/_/g, '/') + '==='.slice((s.length + 3) % 4);
    return Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)).buffer;
  };
  const toStr = (buf) => {
    if (!buf) return undefined;
    let bin = '';
    for (const b of new Uint8Array(buf)) bin += String.fromCharCode(b);
    return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  };
  const creationOptions = (o) => ({
    ...o,
    challenge: toBuf(o.challenge),
    user: { ...o.user, id: toBuf(o.user.id) },
    excludeCredentials: (o.excludeCredentials || []).map((c) => ({ ...c, id: toBuf(c.id) })),
  });
  const requestOptions = (o) => ({
    ...o,
    challenge: toBuf(o.challenge),
    allowCredentials: (o.allowCredentials || []).map((c) => ({ ...c, id: toBuf(c.id) })),
  });
  const credToJson = (cred) => {
    if (typeof cred.toJSON === 'function') {
      try { return cred.toJSON(); } catch (_) { /* repli manuel ci-dessous */ }
    }
    const r = cred.response;
    const response = { clientDataJSON: toStr(r.clientDataJSON) };
    if (r.attestationObject) {
      response.attestationObject = toStr(r.attestationObject);
      response.transports = typeof r.getTransports === 'function' ? r.getTransports() : [];
    } else {
      response.authenticatorData = toStr(r.authenticatorData);
      response.signature = toStr(r.signature);
      response.userHandle = toStr(r.userHandle);
    }
    return {
      id: cred.id,
      rawId: toStr(cred.rawId),
      type: cred.type,
      response,
      authenticatorAttachment: cred.authenticatorAttachment || undefined,
      clientExtensionResults: cred.getClientExtensionResults ? cred.getClientExtensionResults() : {},
    };
  };

  window.coach212Passkey = {
    supported: () => !!(window.PublicKeyCredential && navigator.credentials && window.isSecureContext),
    create: async (json) => {
      const cred = await navigator.credentials.create({ publicKey: creationOptions(JSON.parse(json)) });
      return JSON.stringify(credToJson(cred));
    },
    get: async (json) => {
      const cred = await navigator.credentials.get({ publicKey: requestOptions(JSON.parse(json)) });
      return JSON.stringify(credToJson(cred));
    },
  };
})();
