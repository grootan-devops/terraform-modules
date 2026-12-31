import { util } from '@aws-appsync/utils';

export function request(ctx) {
  return {
    operation: 'GET',
    path: '/orders/_search',
    params: {
      headers: {},
      queryString: {},
      body: {
        size: 50,
        query: {
          bool: {
            must: [{ match: { product: ctx.args.text } }],
            filter: [{ term: { 'customer.keyword': ctx.identity.username } }],
          },
        },
      },
    },
  };
}

export function response(ctx) {
  if (ctx.error) {
    util.error(ctx.error.message, ctx.error.type);
  }
  return ctx.result.hits.hits.map((hit) => hit._source);
}
