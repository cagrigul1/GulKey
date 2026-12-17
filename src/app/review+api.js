import { manageReview } from '../server/feedback';

export function POST(request) {
  return manageReview(request, process.env);
}
