import { util } from '@aws-appsync/utils';
import * as ddb from '@aws-appsync/utils/dynamodb';

const TABLE = 'chat';

export const onPublish = {
  request(ctx) {
    const channel = ctx.info.channel.path;
    return ddb.batchPut({
      tables: { [TABLE]: ctx.events.map(({ id, payload }) => ({ channel, id, ...payload })) },
    });
  },
  response(ctx) {
    if (ctx.error) {
      util.error(ctx.error.message, ctx.error.type);
    }
    return ctx.events;
  },
};
