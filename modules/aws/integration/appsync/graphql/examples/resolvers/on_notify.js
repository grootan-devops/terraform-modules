import { util } from '@aws-appsync/utils';

export function request(ctx) {
  if (ctx.args.customer !== ctx.identity.username) {
    util.unauthorized();
  }
  return { payload: null };
}

export function response(ctx) {
  return null;
}
