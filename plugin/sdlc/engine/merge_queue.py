"""R2 merge queue: gate open PRs in number order, squash-landing each MERGE on a scratch base."""
from common import OFF
from gate import gate


def run(fx):
    B, order, final = fx.base, [], {}
    for pr in fx.open:
        g = final[str(pr['number'])] = gate(fx, pr, fx.base if 'queue' in OFF else B)
        if g['decision'] == 'MERGE':
            H = fx.rev(pr['branch'])
            msg = (f"Land PR #{pr['number']}\n\nIssue: #{pr['issue']}\n"
                   f"Proof: {','.join(fx.cfg['required_checks'])}\nReview: {H[:8]} PASS\n")
            landed = B if 'queue' in OFF else fx.merge(B, H, msg, parents=[B])  # None only if merge_result is off
            if landed:
                order.append(pr['number'])
                B = landed
    return {'order': order, 'final': final}
