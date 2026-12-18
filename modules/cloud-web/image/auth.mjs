import { AlbJwtVerifier } from 'aws-jwt-verify';

export function makeVerifier({ALB_ARN, COGNITO_CLIENT, COGNITO_ISSUER}) {
  if (!ALB_ARN || !COGNITO_CLIENT || !COGNITO_ISSUER) throw Error('Missing ALB configuration');
  return AlbJwtVerifier.create({
    albArn: ALB_ARN, clientId: COGNITO_CLIENT,
    // ALB puts the issuer and expiration in the signed header, not userInfo.
    issuer: null,
    customJwtCheck({header}) {
      if (header.iss !== COGNITO_ISSUER || header.alg !== 'ES256' ||
          !Number.isSafeInteger(Number(header.exp)) || Number(header.exp) <= Date.now() / 1000)
        throw Error('Invalid ALB claims');
    },
  });
}

// Google sends the selected group's display name. Fail closed for a missing
// claim or multiple role groups, even when the email has an explicit grant.
export async function verifiedIdentity(headers, verify) {
  const token = headers['x-amzn-oidc-data'];
  if (typeof token !== 'string' || !token) return;
  const claims = await verify.verify(token);
  const group = claims['custom:access'];
  if (typeof claims.sub !== 'string' || !claims.sub || headers['x-amzn-oidc-identity'] !== claims.sub ||
      typeof claims.email !== 'string' || !claims.email ||
      typeof group !== 'string' || !group || /[,\[\]]/.test(group)) return;
  return {email: claims.email.toLowerCase(), sub: claims.sub, group};
}

let verifier;
export async function authorize(req, res, verify = verifier ??= makeVerifier(process.env)) {
  if (req.method !== 'GET') return false;
  try {
    const user = await verifiedIdentity(req.headers, verify);
    const permitted = (process.env.WEB_VIEWER || '').split(',');
    if (!user || user.group !== process.env.WEB_VIEWER_GROUP || !permitted.includes(user.email)) return false;
    // Re-enter the ALB auth check periodically even for long-lived event streams.
    if (req.url.split('?')[0].endsWith('/events')) {
      const timer = setTimeout(() => res.end(), 300_000);
      res.once('close', () => clearTimeout(timer));
    }
    return {handle: user.email, authMode: 'proxy', canSignOut: false};
  } catch (error) {
    console.warn('Rejected ALB identity', error.name);
    return false;
  }
}
