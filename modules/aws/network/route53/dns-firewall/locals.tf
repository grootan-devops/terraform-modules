locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  rules = merge([
    for group_key, group in var.rule_groups : {
      for key, rule in group.rules : "${group_key}/${key}" => merge(rule, { group = group_key, key = key }) if rule != null
    } if group != null
  ]...)

  domains = {
    for key, rule in local.rules : key => toset([for domain in rule.domains : "${trimsuffix(lower(domain), ".")}."]) if rule.domains != null
  }

  event_detail_types = {
    ALERT = "DNS Firewall Alert"
    BLOCK = "DNS Firewall Block"
  }

  alert_rule_group_ids = distinct(concat(
    [for group in aws_route53_resolver_firewall_rule_group.this : group.id],
    [for association in values(var.associations) : association.rule_group_id if try(association.rule_group == null, false)],
  ))

  alarm_keys = concat(
    [for key in keys(var.rule_groups) : "${key}_queries"],
    [for rule in values(local.rules) : "${rule.group}_${rule.key}_matches" if rule.threat == null],
    [for key in keys(var.associations) : "${key}_vpc_queries"],
  )

  alarm_metrics = merge(
    {
      for key in keys(var.rule_groups) : "${key}_queries" => {
        metric_name = "FirewallRuleGroupQueryVolume"
        dimensions  = { FirewallRuleGroupId = aws_route53_resolver_firewall_rule_group.this[key].id }
        problem     = "More DNS queries than expected match rule group ${key}. Look in the Resolver query logs for the domains and the instances that ask for them."
      }
    },
    {
      for key, rule in local.rules : "${rule.group}_${rule.key}_matches" => {
        metric_name = "FirewallRuleQueryVolume"
        dimensions = {
          FirewallRuleGroupId  = aws_route53_resolver_firewall_rule_group.this[rule.group].id
          FirewallDomainListId = aws_route53_resolver_firewall_rule.this[key].firewall_domain_list_id
        }
        problem = "DNS queries match rule ${rule.key} of rule group ${rule.group}. Look in the Resolver query logs for the instance that asks, and check it for malware. If the domain is good, allow it with a rule of a lower priority."
      } if rule.threat == null
    },
    {
      for key, association in var.associations : "${key}_vpc_queries" => {
        metric_name = "FirewallRuleGroupVpcQueryVolume"
        dimensions = {
          FirewallRuleGroupId = aws_route53_resolver_firewall_rule_group_association.this[key].firewall_rule_group_id
          VpcId               = aws_route53_resolver_firewall_rule_group_association.this[key].vpc_id
        }
        problem = "More DNS queries than expected from the VPC of association ${key} match its rule group. Look in the Resolver query logs of that VPC."
      }
    },
  )

  alarms = {
    for key, alarm in local.alarm_metrics : key => {
      description         = "${alarm.problem} Threshold: ${var.alarms.thresholds[key]} queries in 5 minutes."
      namespace           = "AWS/Route53Resolver"
      metric_name         = alarm.metric_name
      dimensions          = alarm.dimensions
      statistic           = "Sum"
      period              = 300
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = var.alarms.thresholds[key]
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key) && contains(keys(var.alarms.thresholds), key)
  }
}
