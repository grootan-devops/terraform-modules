import { util } from '@aws-appsync/utils';
import * as ddb from '@aws-appsync/utils/dynamodb';

export function request(ctx) {
  const item = { product: ctx.args.product, customer: ctx.identity.username, status: 'PLACED' };
  return ddb.put({ key: { id: util.autoId() }, item });
}

export function response(ctx) {
  if (ctx.error) {
    util.error(ctx.error.message, ctx.error.type);
  }
  ctx.stash.order = ctx.result;
  return ctx.result;
}
