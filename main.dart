import 'package:flutter/material.dart';
import 'home_screen.dart';

void main() => runApp(const VAABApp());

class VAABApp extends StatelessWidget {
  const VAABApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ONLY VIDEO', // Change this internal title here
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: const HomeScreen(),
    );
  }
}

//================================================



// import 'package:flutter/material.dart';
// import 'home_screen.dart';

// void main() => runApp(const VAABApp()); //

// class VAABApp extends StatelessWidget {
//   const VAABApp({super.key});

//   @override
//   Widget build(BuildContext context) {
//     return MaterialApp(
//       title: 'VAAB A/V', // Updated title to reflect Audio+Video
//       debugShowCheckedModeBanner: false,
//       theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
//       home: const ServerScreen(ssid: "EagleTest0"),
//     );
//   }
// }




//===============================
// import 'package:flutter/material.dart';
// import 'home_screen.dart';

// void main() => runApp(const VAABApp());

// class VAABApp extends StatelessWidget {
//   const VAABApp({super.key});

//   @override
//   Widget build(BuildContext context) {
//     return MaterialApp(
//       title: 'ONLY VIDEO', // Change this internal title here
//       debugShowCheckedModeBanner: false,
//       theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
//       home: const HomeScreen(),
//     );
//   }
// }