// Public Firebase client key already used by the Android client. No privileged IAM credential.
export const FIREBASE_KEY = "AIzaSyDCBUYJqrn1Q6AKB9rA5eSBzIUw3dpTWe4";
export const CHAT_DB = "https://a-chess-way-default-rtdb.europe-west1.firebasedatabase.app";
export async function anonymousIdentity() {
  const res = await fetch("https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=" + FIREBASE_KEY, {
    method:"POST", headers:{"content-type":"application/json"}, body:JSON.stringify({returnSecureToken:true})
  });
  if (!res.ok) throw Error("Firebase Auth sign-up HTTP " + res.status);
  const x = await res.json();
  if (!x.localId || !x.refreshToken || !x.idToken) throw Error("Incomplete Firebase identity");
  return x;
}
export async function chatIdToken(refreshToken) {
  if (!refreshToken) throw Error("Chat cleanup identity not configured");
  const res = await fetch("https://securetoken.googleapis.com/v1/token?key=" + FIREBASE_KEY, {
    method:"POST", headers:{"content-type":"application/x-www-form-urlencoded"},
    body:new URLSearchParams({grant_type:"refresh_token",refresh_token:refreshToken})
  });
  if (!res.ok) throw Error("Firebase Auth refresh HTTP " + res.status);
  const x=await res.json();
  if (!x.id_token || !x.user_id) throw Error("Incomplete Firebase token");
  return x.id_token;
}
export function chatDatabase(token) {
  return async (path, method="GET", body, query) => {
    // Firebase ID tokens (not Google OAuth access tokens) are passed as auth.
    const params=new URLSearchParams(query);
    params.set("auth", token);
    let res;
    try {
      res=await fetch(CHAT_DB + "/" + path + ".json?" + params, {
        method,headers:{"content-type":"application/json"},body:body===undefined?undefined:JSON.stringify(body),
        signal:AbortSignal.timeout(20000)
      });
    } catch { throw Error("Chat RTDB network failure"); } // Never log a URL containing an ID token.
    if (!res.ok) throw Error("Chat RTDB " + method + " HTTP " + res.status);
    return res.json();
  };
}
