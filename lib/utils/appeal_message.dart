import 'dart:math';

/// A message in English to appeal the suspension of [screenName], picked at random among [appealMessages].
String appealMessage(String? screenName, {Random? random}) {
  final messages = appealMessages(screenName == null ? 'my account' : 'my account @$screenName');
  return messages[(random ?? Random()).nextInt(messages.length)];
}

/// The messages a user can send to X to appeal the suspension of [account], such as "my account @alice".
List<String> appealMessages(String account) => [
  // They must be true for any user: none says that no rule was broken, nor that no other app was used
  '''
Hello,

I am writing about $account, which was suspended. I mainly use it to read posts from the accounts I follow.

Could you please review this decision? If the suspension stands, I would like to know which rule it relates to, so that I can follow it.

Thank you.''',
  '''
Hi,

I would like to appeal the suspension of $account. Reading the people I follow is most of what I do on X, and I would be glad to have access to it again.

Could someone take another look, and tell me what I should change if something was wrong?

Thanks for your help.''',
  '''
Dear X Support,

I just found out that $account is suspended, and I do not understand which activity led to it. I use X mostly to keep up with the accounts I follow.

I would appreciate a review of my case. If there is a problem, please let me know what it is and I will correct it.

Best regards.''',
  '''
Hello,

Please review the suspension of $account. It matters to me because it is how I follow the topics I care about, and I mostly read there.

If I need to do something to get it back, just tell me what and I will do it.

Thank you for your time.''',
  '''
Hello X team,

I am asking for a second look at the suspension of $account. I spend my time on X reading rather than posting, and I am not sure what caused this.

Could you explain the reason, and restore the account if the review allows it?

Kind regards.''',
];
