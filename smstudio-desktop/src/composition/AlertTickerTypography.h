#pragma once

#include <QVariantMap>
#include <QStringList>
#include <QtGlobal>

namespace AlertTickerTypography {
inline QVariantMap normalize(const QVariantMap& settings) {
    QVariantMap normalized = settings;
    const auto choice = [&settings](const QString& key,
                                    const QString& fallback,
                                    const QStringList& allowed) {
        const QString value = settings.value(key, fallback).toString();
        return allowed.contains(value) ? value : fallback;
    };

    const QString family = settings.value(
        QStringLiteral("fontFamily"), QStringLiteral("Arial")).toString().trimmed();
    normalized.insert(QStringLiteral("fontFamily"),
                      family.isEmpty() ? QStringLiteral("Arial") : family.left(100));
    normalized.insert(QStringLiteral("fontWeight"), choice(
        QStringLiteral("fontWeight"),
        settings.value(QStringLiteral("emergency")).toBool()
            ? QStringLiteral("Bold") : QStringLiteral("Semibold"),
        {QStringLiteral("Light"), QStringLiteral("Regular"),
         QStringLiteral("Medium"), QStringLiteral("Semibold"),
         QStringLiteral("Bold")}));
    normalized.insert(QStringLiteral("textAlignment"), choice(
        QStringLiteral("textAlignment"), QStringLiteral("Left"),
        {QStringLiteral("Left"), QStringLiteral("Center"),
         QStringLiteral("Right")}));
    normalized.insert(QStringLiteral("textTransform"), choice(
        QStringLiteral("textTransform"), QStringLiteral("None"),
        {QStringLiteral("None"), QStringLiteral("Uppercase"),
         QStringLiteral("Lowercase"), QStringLiteral("Capitalize")}));
    normalized.insert(QStringLiteral("textDecoration"), choice(
        QStringLiteral("textDecoration"), QStringLiteral("None"),
        {QStringLiteral("None"), QStringLiteral("Underline"),
         QStringLiteral("Strikethrough")}));
    normalized.insert(QStringLiteral("verticalAlignment"), choice(
        QStringLiteral("verticalAlignment"), QStringLiteral("Center"),
        {QStringLiteral("Top"), QStringLiteral("Center"),
         QStringLiteral("Bottom")}));
    normalized.insert(QStringLiteral("textOverflow"), choice(
        QStringLiteral("textOverflow"), QStringLiteral("Clip"),
        {QStringLiteral("Clip"), QStringLiteral("Wrap"),
         QStringLiteral("Ellipsis")}));
    normalized.insert(QStringLiteral("textDirection"), choice(
        QStringLiteral("textDirection"), QStringLiteral("Left-to-Right"),
        {QStringLiteral("Left-to-Right"), QStringLiteral("Right-to-Left")}));
    normalized.insert(QStringLiteral("textWrapping"),
                      settings.value(QStringLiteral("textWrapping"), false).toBool());
    normalized.insert(QStringLiteral("lineHeight"),
                      qBound(0.5, settings.value(
                          QStringLiteral("lineHeight"), 1.0).toDouble(), 3.0));
    normalized.insert(QStringLiteral("letterSpacing"),
                      qBound(-20.0, settings.value(
                          QStringLiteral("letterSpacing"), 0.0).toDouble(), 40.0));
    normalized.insert(QStringLiteral("textOpacity"),
                      qBound(0, settings.value(
                          QStringLiteral("textOpacity"), 100).toInt(), 100));
    return normalized;
}
}
