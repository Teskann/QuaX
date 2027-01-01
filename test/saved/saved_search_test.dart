import 'package:flutter_test/flutter_test.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/saved/saved_filters.dart';
import 'package:quax/saved/saved_search_model.dart';
import 'package:quax/saved/saved_order.dart';
import 'package:quax/saved/stored_post.dart';
import 'package:quax/utils/content_filter.dart';

import 'saved_posts.dart';

SavedTweet _saved(String id) => SavedTweet(id: id, user: null, content: storedContent(id));

List<String> _found(List<String> ids, {String query = '', SavedFilters filters = SavedFilters.none}) =>
    SavedSearch(query: query, filters: filters).apply(ids.map(_saved).toList()).map((post) => post.id).toList();

void main() {
  for (final (searched, query, id) in [
    ('its text, whatever the case', 'PHOTO 1', photoPost),
    ('words in another order', 'content link', linkPost),
    ('the handle of its author', '@quax_tests', photoPost),
    ('the address of a link', 'github.com', linkPost),
    ('characters X escapes', 'tom & jerry', escapedPost),
    ('the text of the post it quotes', 'simple tweet', quotePost),
  ]) {
    test('Should find a post by $searched', () {
      expect(_found([id], query: query), [id], reason: '"$query" should find the post $id');
    });
  }

  test('Should find a post by the title of its article', () {
    final (:id, :title, :content) = savedArticle();
    final post = SavedTweet(id: id, user: null, content: content);

    expect(SavedSearch(query: title).apply([post]), [post], reason: 'The title shows on the post');
  });

  for (final (description, articles, shown) in [
    ('show the articles with the other posts', ContentFilter.include, ['article', 'link']),
    ('show only the articles', ContentFilter.only, ['article']),
    ('hide the articles', ContentFilter.exclude, ['link']),
  ]) {
    test('Should $description', () {
      final posts = [
        SavedTweet(id: 'article', user: null, content: savedArticle().content),
        SavedTweet(id: 'link', user: null, content: storedContent(linkPost)),
      ];

      expect(SavedSearch(filters: SavedFilters(articles: articles)).apply(posts).map((post) => post.id), shown,
          reason: 'Only the articles of X count as such, not a link to a website');
    });
  }

  test('Should find only the posts holding every word', () {
    expect(_found([photoPost, gifPost], query: 'quax_tests gif'), [gifPost],
        reason: 'The photo has the same author, but not the word "gif"');
  });

  test('Should not search the short links of X', () {
    expect(_found([photoPost, linkPost], query: 't.co'), isEmpty, reason: 'The user never sees these links');
  });

  test('Should skip a post that cannot be read', () {
    final unreadable = SavedTweet(id: '1', user: null, content: '{"idStr":"1","fullText":');
    final photo = _saved(photoPost);

    expect(const SavedSearch(query: 'photo').apply([unreadable, photo]), [photo],
        reason: 'One broken post should not prevent searching the others');
  });

  test('Should show every post when only spaces are typed', () {
    expect(_found([photoPost, linkPost], query: '  '), [photoPost, linkPost], reason: 'There is nothing to search for');
  });

  for (final (media, expected) in [
    (PostMedia.images, [photoPost, photosAndVideosPost]),
    (PostMedia.videos, [photosAndVideosPost]),
    (PostMedia.gifs, [gifPost]),
  ]) {
    test('Should keep only the posts with ${media.name}', () {
      expect(_found([photoPost, gifPost, photosAndVideosPost, linkPost], filters: SavedFilters(media: media)), expected,
          reason: 'A post should show if one of its media is of the chosen type');
    });
  }

  test('Should not find a post whose content is missing', () {
    final post = SavedTweet(id: '1', user: null, content: null);

    expect(const SavedSearch(query: 'a').apply([post]), isEmpty, reason: 'Nothing tells what the post holds');
    expect(const SavedSearch(query: '').apply([post]), [post], reason: 'Without a search, it should still show');
  });

  test('Should sort by the date posted, the newest first, even for short old ids', () {
    final posts = [for (final id in ['99', '2095918690092884214', '20']) SavedTweet(id: id, user: null, content: null)];

    expect(const SavedOrder(sort: SavedSort.datePosted).apply(posts).map((post) => post.id), ['2095918690092884214', '99', '20'],
        reason: 'Ids grow with time, so they should be compared as numbers');
  });

  test('Should keep the last saved first by default', () {
    final posts = [for (final id in ['99', '20', '100']) SavedTweet(id: id, user: null, content: null)];

    expect(const SavedOrder().apply(posts), posts, reason: 'The posts already come from the last saved to the first');
  });

  for (final sort in SavedSort.values) {
    for (final oldestFirst in [false, true]) {
      final order = SavedOrder(sort: sort, oldestFirst: oldestFirst);
      test('Should read back the order saved as ${order.prefValue}', () {
        expect(SavedOrder.parse(order.prefValue), order, reason: 'The order should be remembered');
      });
    }
  }

  for (final (sort, expected) in [
    (SavedSort.dateSaved, [photosAndVideosPost, gifPost, photoPost]),
    (SavedSort.datePosted, [gifPost, photoPost, photosAndVideosPost]),
  ]) {
    test('Should put the oldest first by ${sort.name}', () {
      final posts = [for (final id in [photoPost, gifPost, photosAndVideosPost]) SavedTweet(id: id, user: null, content: null)];

      expect(SavedOrder(sort: sort, oldestFirst: true).apply(posts).map((post) => post.id), expected,
          reason: 'The order should be the reverse of the newest first');
    });
  }
}
