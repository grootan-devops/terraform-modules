import { util } from '@aws-appsync/utils';
import { sql, createPgStatement, toJsonObject } from '@aws-appsync/utils/rds';

export function request(ctx) {
  return createPgStatement(sql`SELECT month, total FROM report WHERE month = ${ctx.args.month}`);
}

export function response(ctx) {
  if (ctx.error) {
    util.error(ctx.error.message, ctx.error.type);
  }
  return toJsonObject(ctx.result)[0];
}
