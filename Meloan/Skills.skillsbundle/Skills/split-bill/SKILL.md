---
name: split-bill
description: Split a bill, receipt or meal with other people in Dues, from one request that can name the people, what was ordered, prices and a tip. Use when the user asks to split, share, go halves on or divide a dinner, bill, check, tab or receipt, or to work out who owes what for it (割り勘, ワリカン, 折半, 分けて, 精算). Not for checking existing balances or reminding someone about money they already owe.
---

# Splitting a Bill

1. Resolve everyone the user mentions to people in Dues. "Me", "I" and "my" mean the person whose Is Me is true. If a name matches no one, ask whether to add them with the Add Person tool before adding, since it might be a nickname for someone already in Dues.
2. Use the Create Receipt tool. Name it after the restaurant or occasion the user mentions, such as "Dinner". The user paid unless they say someone else did. Put everyone mentioned in Participants.
3. Use the Add Item to Receipt tool once per item, passing the receipt from step 2. Leave For empty for anything shared, and set it only when the user says an item was one person's. If the user gives only a total, add one shared item for that amount, then ask whether it already includes tax and service charge. If it does, use the Add Tax tool with Value 0 and Name "Included", which stops Dues adding its automatic charges on top. If the user gives no amounts at all, ask for them instead of guessing.
4. If the user mentions a tip, use the Add Tip tool on the same receipt. Tax and service charge are already applied from the user's settings, so use the Add Tax tool only when the user names a tax or charge.
5. Use the Get Receipt tool and give a one-sentence summary of the total and what each person owes. Take each person's amount from the receipt's Amount Each Person Owes the Payer, and don't work shares out yourself, since Dues applies the user's rounding. Mention anything you assumed, such as treating an item as shared.
6. Offer to remind the people who owe money. A reminder message covers everything that person owes the user across all receipts, not just this one, so say so when offering if their reminder amount differs from their share here. Only if the user agrees, use the Get Reminder Message tool for each of them and send each message to that person with Messages. To share the whole receipt instead, use the Get Receipt Text tool.

If the user corrects an amount, a name or who an item belongs to after the receipt exists, use the Edit Item tool rather than adding the item again.
