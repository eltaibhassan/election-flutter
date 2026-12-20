// import 'package:amin/screens/utils/constants/color.dart';
// import 'package:material_ui/material_ui.dart';

// class MyRadioButtom extends StatelessWidget {
//   final String groupValue;
//   final String value;
//   final String lable;
//   final ValueChanged<String?>? onChanged;
//   const MyRadioButtom({
//     super.key,
//     required this.groupValue,
//     required this.value,
//     required this.lable,
//     required this.onChanged,
//   });

//   @override
//   Widget build(BuildContext context) {
//     return Padding(
//       padding: const EdgeInsets.symmetric(horizontal: 4.0),
//       child: Row(
//         children: [
//           Radio(
//             value: value,
//             groupValue: groupValue,
//             onChanged: onChanged,
//             fillColor: WidgetStateProperty.resolveWith<Color>((
//               Set<WidgetState> states,
//             ) {
//               if (states.contains(WidgetState.disabled)) {
//                 return myPrimary.withValues(alpha: .32);
//               }
//               return myPrimary;
//             }),
//           ),
//           Text(lable, style: Theme.of(context).textTheme.bodyMedium),
//         ],
//       ),
//     );
//   }
// }
