// The Cloudflare part: everything else is in service.js.
import { handle } from './service.js';

export default { fetch: (request, env) => handle(request, env.DB) };
