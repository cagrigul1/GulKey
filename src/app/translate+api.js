import { translate } from '../server/translation';

export function POST(request) {
  return translate(request, process.env);
}
