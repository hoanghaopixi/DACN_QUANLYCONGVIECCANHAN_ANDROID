class WorkspaceModel {
  final int? id;
  final int? userId;
  final String name;
  final String iconName;
  final bool isDefault;
  final bool aiAllowed;

  WorkspaceModel({
    this.id,
    this.userId,
    required this.name,
    this.iconName = 'User',
    this.isDefault = false,
    this.aiAllowed = true,
  });

  factory WorkspaceModel.fromJson(Map<String, dynamic> json) {
    return WorkspaceModel(
      id: (json['id'] as num?)?.toInt(),
      userId: (json['userId'] as num?)?.toInt(),
      name: json['name']?.toString() ?? 'Không gian',
      iconName: json['iconName']?.toString() ?? 'User',
      isDefault: json['isDefault'] as bool? ?? false,
      aiAllowed: json['aiAllowed'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'name': name,
        'iconName': iconName,
        'isDefault': isDefault,
        'aiAllowed': aiAllowed,
      };

  WorkspaceModel copyWith({String? name, bool? aiAllowed}) => WorkspaceModel(
        id: id,
        userId: userId,
        name: name ?? this.name,
        iconName: iconName,
        isDefault: isDefault,
        aiAllowed: aiAllowed ?? this.aiAllowed,
      );
}

class CategoryModel {
  final int? id;
  final int? userId;
  final int? workspaceId;
  final String name;
  final String colorCode;
  final String iconName;
  final bool isDefault;

  CategoryModel({
    this.id,
    this.userId,
    this.workspaceId,
    required this.name,
    this.colorCode = '#10B981',
    this.iconName = 'Folder',
    this.isDefault = false,
  });

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(
      id: (json['id'] as num?)?.toInt(),
      userId: (json['userId'] as num?)?.toInt(),
      workspaceId: (json['workspaceId'] as num?)?.toInt(),
      name: json['name']?.toString() ?? 'Nhóm',
      colorCode: json['colorCode']?.toString() ?? '#10B981',
      iconName: json['iconName']?.toString() ?? 'Folder',
      isDefault: json['isDefault'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        if (workspaceId != null) 'workspaceId': workspaceId,
        'name': name,
        'colorCode': colorCode,
        'iconName': iconName,
        'isDefault': isDefault,
      };
}
