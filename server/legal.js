// The company's legal details, shown in the footer, the Terms and the Privacy Policy. They come from .env
// (COMPANY_NAME, COMPANY_NIF, COMPANY_ADDRESS, COMPANY_EMAIL, COMPANY_PHONE); nothing is invented here.
export function companyInfo(env = process.env) {
  const c = { name: env.COMPANY_NAME || '', nif: env.COMPANY_NIF || '', address: env.COMPANY_ADDRESS || '', email: env.COMPANY_EMAIL || '', phone: env.COMPANY_PHONE || '' };
  return { ...c, complete: !!(c.name && c.nif && c.address && c.email) };
}
