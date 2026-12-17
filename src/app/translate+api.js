import { deferTask } from 'expo-server';
import { refreshExamples, reviewedExamplesFor } from '../server/feedback';
import { translate } from '../server/translation';

export async function POST(request) {
  const response = await translate(request, process.env, fetch, { examples: reviewedExamplesFor });
  if (response.ok) deferTask(() => refreshExamples(process.env));
  return response;
}
