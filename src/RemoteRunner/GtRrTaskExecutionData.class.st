"
GtRrTaskExecutionData holds on to all the information generated when running a task.
"
Class {
	#name : #GtRrTaskExecutionData,
	#superclass : #Object,
	#instVars : [
		'state',
		'handoverTime',
		'resultReceivedTime',
		'startTime',
		'endTime',
		'workerAttributes',
		'errorDetails',
		'additionalData',
		'resourceReport'
	],
	#category : #'RemoteRunner-Tasks'
}

{ #category : #lejsonv4 }
GtRrTaskExecutionData class >> leJsonV4Name [

	^ #gtRrTaskExecutionData
]

{ #category : #accessing }
GtRrTaskExecutionData >> additionalData [

	^ additionalData ifNil: [ additionalData := GtStringContentDictionary new ]
]

{ #category : #accessing }
GtRrTaskExecutionData >> additionalData: anObject [

	additionalData := anObject
]

{ #category : #accessing }
GtRrTaskExecutionData >> additionalDataAt: key [

	^ additionalData at: key
]

{ #category : #accessing }
GtRrTaskExecutionData >> additionalDataAt: key ifAbsent: absentBlock [

	^ additionalData at: key ifAbsent: absentBlock
]

{ #category : #accessing }
GtRrTaskExecutionData >> additionalDataAt: key put: value [

	^ self additionalData at: key put: value.
]

{ #category : #accessing }
GtRrTaskExecutionData >> duration [
	^ (self startTime isNotNil and: [ self endTime isNotNil ]) 
		ifTrue: [ self endTime - self startTime ]
		ifFalse: [ nil ]
]

{ #category : #accessing }
GtRrTaskExecutionData >> durationOnRunner [
	^ (self handoverTime isNotNil and: [ self resultReceivedTime isNotNil ]) 
		ifTrue: [ self resultReceivedTime - self handoverTime ]
		ifFalse: [ nil ]
]

{ #category : #accessing }
GtRrTaskExecutionData >> durationOnWorker [
	^ self duration
]

{ #category : #accessing }
GtRrTaskExecutionData >> endTime [

	^ endTime
]

{ #category : #accessing }
GtRrTaskExecutionData >> endTime: anObject [

	endTime := anObject
]

{ #category : #accessing }
GtRrTaskExecutionData >> errorDetails [

	^ errorDetails
]

{ #category : #accessing }
GtRrTaskExecutionData >> errorDetails: aGtErrorDetails [
	"Set the error details of the receiver.
	Asynchronous events may cause multiple attempts at setting the details, use the first one"

	errorDetails ifNotNil: [ ^ self ].
	errorDetails := aGtErrorDetails
]

{ #category : #accessing }
GtRrTaskExecutionData >> executionDate [
	"Answer the date on which the receiver was executed.
	Strictly speaking this is based on the endTime, however if it is absent, use the startTime or handoverTime."
	
	^ (endTime ifNil:
		[ startTime ifNil:
			[ handoverTime ] ] ) asDate.
]

{ #category : #accessing }
GtRrTaskExecutionData >> externalMemReport [

	^ resourceReport externalMemReport
]

{ #category : #accessing }
GtRrTaskExecutionData >> failedTaskExecutionData [
	 self additionalData ifNil: [ ^ nil ].
	 
	^ self additionalData 
		includesKey: #failedTaskExecutionData
]

{ #category : #accessing }
GtRrTaskExecutionData >> gapBetweenEndTimeAndReceivingResults [
	^ self endTime 
		ifNotNil: [ :anEndTime |
			self resultReceivedTime - anEndTime ]
]

{ #category : #accessing }
GtRrTaskExecutionData >> gapBetweenHandoverAndStartTime [
	^ self startTime
 		ifNotNil: [ :aStartTime |
  			self handoverTime ifNotNil: [ :aHandoverTime |
					aStartTime - aHandoverTime] ]
]

{ #category : #'memory usage' }
GtRrTaskExecutionData >> gtSpecificSizeInMemory [
	^ (DTObjectGraphTraversal new  
			skipNil;
			skipSymbols;
			computeMemorySizeFor: self)
]

{ #category : #'gt - extensions' }
GtRrTaskExecutionData >> gtViewAdditionalDataFor: aView [
	<gtView>

	self additionalData ifNil: [ ^ aView empty ].
	self additionalData ifEmpty: [ ^ aView empty ].
	
	^ aView forward
		title: 'Additional Data';
		priority: 40;
		object: [ self additionalData ];
		view: #gtLiveFor:
]

{ #category : #'gt - extensions' }
GtRrTaskExecutionData >> gtViewErrorTraceFor: aView [
	<gtView>
	
	self hasErrors ifFalse: [ ^ aView empty ].
	
	^ aView forward 
		title: 'Error trace';
		object: [ self errorDetails ];
		view: #gtTraceFor:
]

{ #category : #'gt - extensions' }
GtRrTaskExecutionData >> gtViewWorkerAttributesFor: aView [
	<gtView>
	
	workerAttributes ifNil: [ ^ aView empty ].
	^ aView forward 
		title: 'Worker attributes';
		object: [ workerAttributes ];
		view: #gtItemsFor:
]

{ #category : #accessing }
GtRrTaskExecutionData >> handoverTime [

	^ handoverTime
]

{ #category : #accessing }
GtRrTaskExecutionData >> handoverTime: anObject [

	handoverTime := anObject
]

{ #category : #testing }
GtRrTaskExecutionData >> hasCompleted [

	^ #(completed terminated cancelled) includes: self state
]

{ #category : #testing }
GtRrTaskExecutionData >> hasErrors [

	^ errorDetails isNotNil
]

{ #category : #testing }
GtRrTaskExecutionData >> hasFailedTaskData [
	 self additionalData ifNil: [ ^ false ].
	 
	^ self additionalData 
		includesKey: #failedTaskExecutionData
]

{ #category : #initialization }
GtRrTaskExecutionData >> initialize [

	super initialize.
	state := #notStarted.
]

{ #category : #testing }
GtRrTaskExecutionData >> isInImage [

	^ workerAttributes 
		at: #workerInImage
		ifAbsent: [ false ]
]

{ #category : #testing }
GtRrTaskExecutionData >> isLocalWorker [

	^ (workerAttributes at: #workerIpAddress ifAbsent: [ ]) = '127.0.0.1'
]

{ #category : #accessing }
GtRrTaskExecutionData >> jobId [

	^ workerAttributes at: #workerJobId
]

{ #category : #accessing }
GtRrTaskExecutionData >> numberOfPreviousRetries [
	additionalData ifNil: [ ^ 0 ].
	^ additionalData 
		at: #failedTaskExecutionData
		ifPresent: [ :failedData |
			1 + failedData numberOfPreviousRetries ]
		ifAbsent: [ 0 ]
]

{ #category : #accessing }
GtRrTaskExecutionData >> previousRetriesExecutionData [
	additionalData ifNil: [ ^ #() ].
	^ additionalData 
		at: #failedTaskExecutionData
		ifPresent: [ :failedData |
			{failedData} , failedData previousRetriesExecutionData ]
		ifAbsent: [ #() ]
]

{ #category : #accessing }
GtRrTaskExecutionData >> resourceReport [

	^ resourceReport
]

{ #category : #accessing }
GtRrTaskExecutionData >> resourceReport: anObject [

	resourceReport := anObject
]

{ #category : #accessing }
GtRrTaskExecutionData >> resultReceivedTime [

	^ resultReceivedTime
]

{ #category : #accessing }
GtRrTaskExecutionData >> resultReceivedTime: anObject [

	resultReceivedTime := anObject
]

{ #category : #accessing }
GtRrTaskExecutionData >> startTime [

	^ startTime
]

{ #category : #accessing }
GtRrTaskExecutionData >> startTime: anObject [

	startTime := anObject
]

{ #category : #accessing }
GtRrTaskExecutionData >> state [
	"Answer a Symbol indicating the inferred state of the receiver.
	One of: #notStarted, #started, #cancelled, #terminating, #terminated, #completed.
	The errorDetails are used to determine if the task completed successfully, why and where it was terminated, etc."

	^ state
]

{ #category : #accessing }
GtRrTaskExecutionData >> state: aSymbol [
	| index currentIndex aState |

	aState := aSymbol asSymbol.
	index := self states indexOf: aState.
	index = 0 ifTrue:
		[ self error: 'Invalid job state: ', aSymbol printString ].
	currentIndex := self states indexOf: state.
	index <= currentIndex ifTrue: [ ^ self ].

	state := aState.
]

{ #category : #accessing }
GtRrTaskExecutionData >> states [
	"Answer the valid states for the receiver"

	^ #(#notStarted #started #terminating #cancelled #terminated #completed)
]

{ #category : #accessing }
GtRrTaskExecutionData >> updateFromWorker: aGtRrWorkerExecutionData [
	"Update the receiver based on the supplied data"

	startTime := aGtRrWorkerExecutionData startTime.
	endTime := aGtRrWorkerExecutionData endTime.
	self errorDetails: aGtRrWorkerExecutionData errorDetails.
	resourceReport := aGtRrWorkerExecutionData resourceReport.
	aGtRrWorkerExecutionData additionalData ifNotNil: [ :data |
		self additionalData addAll: data ].
]

{ #category : #accessing }
GtRrTaskExecutionData >> workerAttributes [

	^ workerAttributes
]

{ #category : #accessing }
GtRrTaskExecutionData >> workerAttributes: anObject [

	workerAttributes := anObject
]

{ #category : #accessing }
GtRrTaskExecutionData >> workerDirectory [

	^ self workerAttributes at: #workingDirectory
]

{ #category : #accessing }
GtRrTaskExecutionData >> workerId [
	^ self workerAttributes ifNotNil: [ :attributes |
		attributes at: 'id' ifAbsent: [ nil ] ]
]

{ #category : #accessing }
GtRrTaskExecutionData >> workerIndex [
	"Answer the worker index derived from the working directory"
	| dir indexStart |

	dir := self workerDirectory.
	indexStart := dir size.
	[ (dir at: indexStart) isDigit ] whileTrue:
		[ indexStart := indexStart - 1 ].
	^ (dir copyFrom: indexStart + 1 to: dir size) asNumber
]

{ #category : #accessing }
GtRrTaskExecutionData >> workerIpAddress [
	^ self workerAttributes ifNotNil: [ :attributes |
		attributes at: 'workerIpAddress' ifAbsent: 
			[ attributes at: 'awsInstanceIp' ifAbsent: [ nil ] ] ]
]

{ #category : #accessing }
GtRrTaskExecutionData >> workerMachineId [
	^ self workerAttributes ifNotNil: [ :attributes |
		attributes at: 'awsInstanceId' ifAbsent: [ nil ] ]
]

{ #category : #accessing }
GtRrTaskExecutionData >> workerMachineRegion [
	^ self workerAttributes ifNotNil: [ :attributes |
		attributes at: 'awsRegion' ifAbsent: [ nil ] ]
]

{ #category : #accessing }
GtRrTaskExecutionData >> workerMachineType [
	^ self workerAttributes ifNotNil: [ :attributes |
		attributes at: 'awsInstanceType' ifAbsent: [ nil ] ]
]
