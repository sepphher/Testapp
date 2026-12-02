class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.pages,
    required this.coverColor,
    required this.coverUrl,
    required this.kind,
  });

  final int id;
  final String title;
  final String author;
  final int pages;
  final int coverColor;
  final String coverUrl;
  final String kind;
}

class AppUser {
  const AppUser({required this.name, required this.phone});
  final String name;
  final String phone;
}
