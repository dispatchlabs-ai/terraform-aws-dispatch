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

let verifier;
export async function authorize(req, res, verify = verifier ??= makeVerifier(process.env)) {
  const token = req.headers['x-amzn-oidc-data'];
  if (req.method !== 'GET' || typeof token !== 'string') return false;
  try {
    const user = await verify.verify(token);
    const permitted = (process.env.WEB_VIEWER || '').split(',');
    if (!user.sub || req.headers['x-amzn-oidc-identity'] !== user.sub ||
        typeof user.email !== 'string' || !user.email || !permitted.includes(user.email.toLowerCase())) return false;
    // Re-enter the ALB auth check periodically even for long-lived event streams.
    if (req.url.split('?')[0].endsWith('/events')) {
      const timer = setTimeout(() => res.end(), 300_000);
      res.once('close', () => clearTimeout(timer));
    }
    return {handle: user.email.toLowerCase(), authMode: 'proxy', canSignOut: false};
  } catch (error) {
    console.warn('Rejected ALB identity', error.name);
    return false;
  }
}
