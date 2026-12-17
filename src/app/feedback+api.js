import { deferTask } from 'expo-server';
import { submitFeedback } from '../server/feedback';

export function POST(request) {
  return submitFeedback(request, process.env, task => deferTask(async () => {
    try { await task(); } catch { console.error('GulKey review job failed'); }
  }));
}
